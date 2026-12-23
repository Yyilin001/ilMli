package com.composeim

import androidx.compose.runtime.*
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.io.IOException
import java.net.Socket
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Test

class PrivacyTest : GatewayUiFixture() {
    private val sockets = CopyOnWriteArrayList<Socket>()
    @Volatile private var offline = false
    override fun trackAccountSocket(socket: Socket) {
        sockets.add(socket)
        if (offline) {
            socket.close()
            throw IOException("Account disconnected")
        }
    }

    @Test fun directReceiptsAndTypingRespectPrivacy() = fixture { context, name, account, peer ->
        runBlocking {
            val owner = account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "接收方"))
            try {
                val sender = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "发送方"))
                val first = account.contacts(owner)
                val second = peer.contacts(sender)
                first.change(first.prepare(first.state(sender.user), ContactAction.REQUEST))
                second.change(second.prepare(second.state(owner.user), ContactAction.ACCEPT))
                val room = first.openDirectRoom(ContactCommand(owner.user, sender.user, null, 0))
                val api = account.preferences(owner)
                suspend fun direct(enabled: Boolean) {
                    val previous = api.read(PreferenceKind.READ_RECEIPTS)
                    val value = PrivacySetting.ReadReceipts(enabled, true)
                    if (previous.setting != value) api.update(PreferenceChange(previous, value))
                }
                direct(false)
                val queue = MessageOutbox(context, sender)
                suspend fun send(body: String) = peer.withRealtime { queue.deliver(it, queue.enqueue(room, body)) as Delivery.Sent }
                val initial = send("未开启回执")
                val feed = MessagingClient(context, account, owner)
                feed.open(room)
                feed.markVisible(room, initial.sequence)
                val job = launch { feed.run() }
                try {
                    suspend fun awaitHead(seq: Long) = withTimeout(25000) {
                        feed.state.first { it.online && it.coverage?.through == seq }
                    }
                    awaitHead(initial.sequence)
                    val later = send("仍未开启回执")
                    val inbox = awaitHead(later.sequence)
                    val status = inbox.rooms.single { it.entry.room == room }.status as ConversationStatus.Ready
                    check(status.readThrough < initial.sequence && status.unreadCount == 2)
                    direct(true)
                    feed.markVisible(room, later.sequence)
                    withTimeout(25000) {
                        feed.state.first { state ->
                            val ready = state.rooms.singleOrNull { it.entry.room == room }?.status as? ConversationStatus.Ready
                            ready?.readThrough == later.sequence && ready.unreadCount == 0
                        }
                    }
                    val observer = MessagingClient(context, peer, sender)
                    observer.open(room)
                    observer.activity.foreground(true)
                    feed.activity.foreground(true)
                    val watcher = launch { observer.run() }
                    try {
                        withTimeout(25000) {
                            observer.activity.state.first { it.room == room && it.typingSubscribed }
                            feed.activity.state.first { it.room == room && it.typingSubscribed }
                        }
                        suspend fun publish(value: Boolean) {
                            val previous = api.read(PreferenceKind.LIVE_ACTIVITY)
                            val desired = PrivacySetting.LiveActivity(value, value)
                            val updated = api.update(PreferenceChange(previous, desired))
                            withTimeout(15000) { feed.preferences.first { updated in it } }
                        }
                        suspend fun awaitTyping() = observer.activity.state.first { it.typingUntil > System.currentTimeMillis() }
                        suspend fun expectTyping(stage: String) {
                            check(withTimeoutOrNull(12000) { awaitTyping() } != null) { "No typing signal $stage" }
                        }
                        feed.activity.input(room, true)
                        expectTyping("before disabling")
                        publish(false)
                        check(withTimeoutOrNull(12000) {
                            observer.activity.state.first { it.typingUntil == 0L && it.onlineUntil == 0L }
                        } != null) {
                            val hint = observer.activity.state.value
                            "Suppression missing. Typing deadline ${hint.typingUntil}, presence deadline ${hint.onlineUntil}"
                        }
                        feed.activity.input(room, true)
                        publish(true)
                        // A keystroke made while sharing was off must never be replayed.
                        check(withTimeoutOrNull(1000) { awaitTyping() } == null)
                        feed.activity.input(room, true)
                        expectTyping("after enabling")
                    } finally { watcher.cancelAndJoin() }
                } finally { job.cancelAndJoin() }
            } finally { account.signOut() }
        }
    }

    @Test fun pendingChangeSurvivesDisconnectedRestart() = fixture { context, name, account, peer ->
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "中断恢复")) }
        val other = runBlocking { peer.signIn("user_$name", password) }
        val api = account.preferences(owner)
        val tablet = peer.preferences(other)
        val current = mutableStateOf(NativeModel(context, account))
        val kind = PreferenceKind.READ_RECEIPTS
        fun open() {
            tap("我的")
            rule.onNodeWithText("隐私设置").performScrollTo().performClick()
            waitFor(hasTestTag("privacy-direct"))
        }
        try {
            rule.setContent { key(current.value) { NativeApp(current.value) } }
            open()
            rule.waitUntil(20000) { current.value.ui.value.preferences.size == 4 }
            val previous = runBlocking { tablet.read(kind) }
            val baseline = previous.setting as PrivacySetting.ReadReceipts
            offline = true
            sockets.forEach { it.close() }
            val direct = rule.onNodeWithTag("privacy-direct")
            direct.performScrollTo().performClick()
            waitFor(hasText("已读回执 · 等待确认"))
            direct.assertIsNotEnabled()
            rule.onNodeWithTag("privacy-group").assertIsNotEnabled()
            rule.onNodeWithTag("privacy-friends").assertIsEnabled()
            val work = runBlocking { api.pending().single().change }
            check(work.previous == previous && work.setting == baseline.copy(direct = !baseline.direct))
            check(runBlocking { tablet.read(kind) } == previous)
            runBlocking { current.value.viewModelScope.coroutineContext.job.cancelAndJoin() }
            blockGateway = true
            rule.runOnUiThread { current.value = NativeModel(context, account) }
            open()
            waitFor(hasText("已读回执 · 等待确认"))
            check(runBlocking { api.pending().single().change } == work)
            offline = false
            blockGateway = false
            val result = PreferenceSnapshot(owner.user, previous.revision + 1, work.setting)
            rule.waitUntil(25000) {
                val state = current.value.ui.value
                state.online && result in state.preferences && kind !in state.pendingPreferences && kind !in state.savingPreferences
            }
            direct.assertIsEnabled()
            check(runBlocking { api.pending().isEmpty() && tablet.read(kind) == result && api.recover(work) == result })

            // A superseded command must settle as a conflict without undoing the other device.
            val stale = PreferenceChange(result, baseline)
            runBlocking {
                api.enqueue(stale)
                val newer = tablet.update(PreferenceChange(result,
                    (result.setting as PrivacySetting.ReadReceipts).copy(group = !baseline.group)))
                val failure = runCatching { api.resume(stale) }.exceptionOrNull()
                check(failure is PreferenceRejected && failure.reason == "revisionConflict")
                check(api.pending().isEmpty() && api.read(kind) == newer)
            }
        } finally {
            offline = false
            blockGateway = false
            current.value.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun sameAccountAndOfflineRestart() = fixture { context, name, account, peer ->
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "隐私测试")) }
        val tablet = runBlocking { peer.signIn("user_$name", password) }
        check(owner.user == tablet.user && owner.device != tablet.device)
        val api = peer.preferences(tablet)
        val current = mutableStateOf(NativeModel(context, account))
        fun open() {
            tap("我的")
            rule.onNodeWithText("隐私设置").performScrollTo().performClick()
            waitFor(hasText("接收陌生人消息"))
        }
        fun awaitValues(expected: List<PreferenceSnapshot>) {
            rule.waitUntil(25000) { current.value.ui.value.preferences == expected }
        }
        try {
            rule.setContent { key(current.value) { NativeApp(current.value) } }
            open()
            val baseline = runBlocking { PreferenceKind.entries.map { api.read(it) } }
            awaitValues(baseline)
            val changed = runBlocking {
                baseline.map { snapshot ->
                    val opposite = when (val setting = snapshot.setting) {
                        is PrivacySetting.StrangerMessages -> setting.copy(allow = !setting.allow)
                        is PrivacySetting.FriendRequests -> setting.copy(allow = !setting.allow)
                        is PrivacySetting.ReadReceipts -> setting.copy(direct = !setting.direct, group = !setting.group)
                        is PrivacySetting.LiveActivity -> setting.copy(online = !setting.online, typing = !setting.typing)
                    }
                    api.update(PreferenceChange(snapshot, opposite))
                }
            }
            awaitValues(changed)
            val receipts = changed.single { it.setting.kind == PreferenceKind.READ_RECEIPTS }
            val pair = receipts.setting as PrivacySetting.ReadReceipts
            val direct = rule.onNodeWithTag("privacy-direct")
            if (pair.direct) direct.assertIsOn() else direct.assertIsOff()
            direct.performScrollTo().performClick()
            val saved = receipts.copy(revision = receipts.revision + 1, setting = pair.copy(direct = !pair.direct))
            val confirmed = changed.map { if (it == receipts) saved else it }
            awaitValues(confirmed)
            runBlocking {
                val local = PersonalSync(context, tablet)
                check(local.preferences() == changed)
                peer.withRealtime { local.synchronize(it, requireSnapshot = true) }
                check(local.preferences() == confirmed)
                check(api.read(PreferenceKind.READ_RECEIPTS) == saved)
            }
            runBlocking { current.value.viewModelScope.coroutineContext.job.cancelAndJoin() }
            offline = true
            blockGateway = true
            sockets.forEach { it.close() }
            rule.runOnUiThread { current.value = NativeModel(context, account) }
            open()
            awaitValues(confirmed)
            rule.onNodeWithTag("privacy-direct").assertIsNotEnabled()
            val latest = runBlocking { api.update(PreferenceChange(saved, pair)) }
            offline = false
            blockGateway = false
            val finalValues = confirmed.map { if (it == saved) latest else it }
            awaitValues(finalValues)
            rule.waitUntil(15000) { current.value.ui.value.online }
            rule.onNodeWithTag("privacy-direct").assertIsEnabled()

            fun logout() {
                runBlocking { account.signOut() }
                rule.waitUntil(15000) { current.value.ui.value.id == null }
                check(current.value.ui.value.preferences.isEmpty())
                waitFor(hasText("注册"))
            }
            logout()
            val renewed = runBlocking { account.signIn("user_$name", password) }
            check(renewed.user == owner.user && renewed.device != owner.device)
            open()
            awaitValues(finalValues)
            logout()
            val different = runBlocking {
                account.signIn("new_$name", UUID.randomUUID().toString(), Registration("new$name", "另一账号"))
            }
            check(different.user != owner.user)
            open()
            awaitValues(runBlocking { PreferenceKind.entries.map { account.preferences(different).read(it) } })
            check(current.value.ui.value.preferences.all { it.user == different.user })
        } finally {
            offline = false
            blockGateway = false
            current.value.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
