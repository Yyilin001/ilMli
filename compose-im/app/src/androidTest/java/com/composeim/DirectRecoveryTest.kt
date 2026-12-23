package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import org.junit.Test

class DirectRecoveryTest : NativeUiFixture() {
    @Test fun restrictedNoticeSurvivesRecoveryWithoutReplayingFailedSend() = recovery(false)
    @Test fun acceptedFriendRestoresSendingWithoutAnotherDevice() = recovery(true)

    private fun recovery(friend: Boolean) = fixture { context, name, account, peer ->
        val args = InstrumentationRegistry.getArguments()
        val nonce = args.getString("noticeFixture")
        val epoch = args.getString("epochFixture")
        val handle = "user_${epoch ?: nonce ?: name}"
        val password = if (nonce == null) UUID.randomUUID().toString() else "localpassword"
        val tablet = if (friend) null else AccountClient.create(context, URL("https://LOCALHOST:" + args.getString("accountPort")),
            "localhost", args.getString("gatewayPort")!!.toInt(), AccountClient.realtimeSocketFactory(arrayOf(trustManager())))
        val viewer = runBlocking { account.signIn(handle, password, Registration("id$name", "发送人")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接收人")) }
        val contacts = peer.contacts(other)
        val first = "收到第一条"
        val queued = "此前排队的消息"
        val retry = "等待手动重试"
        val model = NativeModel(context, account)
        try {
            val room = runBlocking {
                val sender = account.contacts(viewer)
                sender.change(sender.prepare(sender.state(other.user), ContactAction.REQUEST))
                contacts.change(contacts.prepare(contacts.state(viewer.user), ContactAction.ACCEPT))
                sender.openDirectRoom(ContactCommand(viewer.user, other.user, null, 0))
            }
            val queuedSend = runBlocking {
                val incoming = MessageOutbox(context, other)
                peer.withRealtime { check(incoming.deliver(it, incoming.enqueue(room, first)) is Delivery.Sent) }
                tablet?.let { client ->
                    val second = client.signIn(handle, password)
                    check(second.user == viewer.user && second.device != viewer.device)
                    val offline = MessageOutbox(context, second)
                    offline to offline.enqueue(room, queued)
                }
            }
            rule.setContent { NativeApp(model) }
            waitFor(hasTestTag("conversation-$room"))
            rule.onNodeWithTag("conversation-$room").performClick()
            waitFor(hasText(first))
            fun block(action: ContactAction) = runBlocking {
                contacts.change(contacts.prepare(contacts.state(viewer.user), action))
            }
            val initial = model.ui.value.rooms.single { it.entry.room == room }.entry
            val peerEntry = if (epoch == null) null else runBlocking {
                peer.withRealtime { RoomDirectory(it).list().single { entry -> entry.room == room } }
            }
            block(ContactAction.BLOCK)
            rule.onNodeWithTag("message").performTextInput(retry)
            rule.onNodeWithContentDescription("发送").performClick()
            val restricted = hasContentDescription("系统提示，当前无法向此会话发送消息")
            waitFor(restricted)
            rule.waitUntil(20000) { model.ui.value.failed.size == 1 }
            // A viewer-only timeline entry and a capability change are separate sync records.
            waitFor(hasTestTag("message") and isNotEnabled())
            rule.onNodeWithTag("message").assertIsNotEnabled()
            rule.onNodeWithText("重试").assertDoesNotExist()
            val notice = model.ui.value.notices.single()
            check(notice.kind == TimelineNotice.Kind.DIRECT_MESSAGE_RESTRICTED)
            check(model.ui.value.failed.single().reason == SendRejection.DIRECT_POLICY_DENIED)
            if (epoch != null) {
                check(initial.ownerEpoch == 0L)
                check(epoch.matches(Regex("[a-f0-9]{16}")))
                check(context.filesDir.resolve("$epoch-denied").createNewFile())
                runBlocking {
                    // The viewer already has a live session owned by NativeModel.
                    peer.withRealtime { session ->
                        val prior = checkNotNull(peerEntry)
                        check(prior.ownerEpoch == initial.ownerEpoch)
                        val directory = RoomDirectory(session)
                        val next = kotlinx.coroutines.withTimeout(15000) {
                            var entry = prior
                            while (entry.ownerEpoch == initial.ownerEpoch) {
                                kotlinx.coroutines.delay(250)
                                entry = directory.list().single { it.room == room }
                            }
                            entry
                        }
                        check(next == prior.copy(ownerEpoch = 1))
                        // A routing-only change need not publish a personal event.
                        rule.runOnUiThread { model.refreshDirectory() }
                        check(directory.status(listOf(prior))[room] is ConversationStatus.Retry)
                        // The gateway may still have the old owner cached for 30 seconds.
                        val fresh = kotlinx.coroutines.withTimeout(60000) {
                            var status = directory.status(listOf(next)).getValue(room)
                            while (status is ConversationStatus.Retry) {
                                val ui = model.ui.value
                                check(ui.queued.isEmpty() && ui.rooms.single { it.entry.room == room }.details.directCanSend == false)
                                kotlinx.coroutines.delay(status.afterSeconds.coerceAtLeast(1) * 1000)
                                status = directory.status(listOf(next)).getValue(room)
                            }
                            status
                        }
                        check(fresh is ConversationStatus.Ready && fresh.head == 1L && fresh.preview?.text == first)
                    }
                }
                rule.waitUntil(60000) { model.ui.value.rooms.any {
                    it.entry == initial.copy(ownerEpoch = 1) && it.status is ConversationStatus.Ready
                } }
                rule.onNodeWithTag("message").assertIsNotEnabled()
                check(model.ui.value.rooms.single { it.entry.room == room }.details.directCanSend == false)
                check(model.ui.value.failed.single().message.text == retry && model.ui.value.queued.isEmpty())
            }
            block(ContactAction.UNBLOCK)
            if (friend) {
                val personal = PersonalSync(context, viewer)
                fun awaitRelationship(status: RelationshipStatus) = rule.waitUntil(20000) {
                    runBlocking { personal.relationships() }.any { it.target == other.user && it.status == status }
                }
                rule.runOnUiThread { model.manage(other.user, ContactAction.REQUEST) }
                awaitRelationship(RelationshipStatus.OUTGOING)
                rule.onNodeWithTag("message").assertIsNotEnabled()
                rule.onNodeWithText("重试").assertDoesNotExist()
                check(model.ui.value.queued.isEmpty())
                block(ContactAction.ACCEPT)
                awaitRelationship(RelationshipStatus.ACCEPTED)
            } else {
                // Unblocking alone does not publish a positive capability.
                val (offline, item) = checkNotNull(queuedSend)
                runBlocking {
                    checkNotNull(tablet).withRealtime { session -> check(offline.deliver(session, item) is Delivery.Sent) }
                }
                waitFor(hasText(queued))
            }
            waitFor(hasText("重试"))
            rule.onNodeWithTag("message").assertIsEnabled()
            rule.onNode(restricted).assertHasNoClickAction()
            val beforeRetry = if (friend) listOf(first) else listOf(queued, first)
            check(model.ui.value.messages.map { it.text } == beforeRetry)
            check(model.ui.value.failed.single().message.text == retry)
            if (epoch != null) {
                rule.onNodeWithTag("message").performTextInput("保留草稿")
                val outbox = MessageOutbox(context, viewer)
                rule.waitUntil(10000) { runBlocking { room in outbox.drafts() } }
            }
            tap("重试")
            rule.waitUntil(20000) {
                val ui = model.ui.value
                ui.failed.isEmpty() && ui.queued.isEmpty() && ui.messages.firstOrNull()?.text == retry
            }
            val ui = model.ui.value
            check(ui.messages.map { it.text } == listOf(retry) + beforeRetry)
            check(ui.notices.single() == notice)
            check(ui.messages.last().timelineSequence < notice.timelineSequence &&
                notice.timelineSequence < ui.messages[ui.messages.lastIndex - 1].timelineSequence)
            check(ui.rooms.single { it.entry.room == room }.details.directCanSend == true)
            runBlocking {
                if (epoch != null) {
                    val restored = MessagingClient(context, account, viewer)
                    restored.restoreInbox()
                    val row = restored.state.value.rooms.single { it.entry.room == room }
                    check(row.entry == initial.copy(ownerEpoch = 1) && row.details.directCanSend == true)
                    check((row.status as ConversationStatus.Ready).preview?.text == retry)
                    check(model.draft(room).text == "保留草稿")
                    val memory = ChatMemory(MessageOutbox(context, viewer))
                    memory.restore()
                    check(memory.draft(room).text == "保留草稿")
                }
                val history = RoomHistory(context, other)
                val personal = PersonalSync(context, other)
                peer.withRealtime { session ->
                    history.synchronize(session, room)
                    personal.synchronize(session, requireSnapshot = true)
                }
                check(history.messages(room).map { it.id } == ui.messages.map { it.id })
                check(personal.timelineNotices(room).isEmpty())
            }
            if (nonce != null) android.util.Log.i("IMDirectFixture",
                "$nonce $room ${notice.event} ${notice.timelineSequence} ${other.user} ${ui.messages.reversed().joinToString(",") { it.id.toString() }}")
        } finally {
            runBlocking {
                model.viewModelScope.coroutineContext.job.cancelAndJoin()
                tablet?.signOut()
                account.signOut()
            }
        }
    }
}
