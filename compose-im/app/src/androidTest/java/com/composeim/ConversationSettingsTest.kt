package com.composeim

import androidx.compose.runtime.*
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.*
import org.junit.Test

class ConversationSettingsTest : GatewayUiFixture() {
    @Test fun offlineRestartAndCompetingDevice() = fixture { context, name, account, peer ->
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "会话测试")) }
        val tablet = runBlocking { peer.signIn("user_$name", password) }
        check(owner.user == tablet.user && owner.device != tablet.device)
        val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "会话测试群", emptyList())) }
        val current = mutableStateOf(NativeModel(context, account))
        val api = account.conversationEdits(owner)
        val tag = "conversation-$room"
        fun state() = current.value.ui.value
        fun awaitRevision(revision: Long): ConversationDetails {
            rule.waitUntil(25000) {
                state().online && room !in state().pendingConversations && room !in state().savingConversations &&
                    state().rooms.singleOrNull { it.entry.room == room }?.details?.revision == revision
            }
            return state().rooms.single { it.entry.room == room }.details
        }
        fun change(label: String) {
            waitFor(hasTestTag(tag))
            rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.OnLongClick)
            tap(label)
        }
        fun disconnect() {
            blockGateway = true
            gateway.get().close()
            rule.waitUntil(15000) { !state().online }
        }
        try {
            rule.setContent { key(current.value) { NativeApp(current.value) } }
            awaitRevision(0)
            disconnect()
            change("置顶")
            waitFor(hasText("设置待确认"))
            val original = runBlocking { api.pending(room).single() }
            check(original.pinned && original.revision == 0L)
            runBlocking { current.value.viewModelScope.coroutineContext.job.cancelAndJoin() }
            rule.runOnUiThread { current.value = NativeModel(context, account) }
            waitFor(hasText("设置待确认"))
            check(runBlocking { api.pending(room).single() } == original)
            blockGateway = false
            check(awaitRevision(1).pinned)
            waitFor(hasContentDescription("置顶"))
            val start = System.currentTimeMillis()
            change("免打扰 8 小时")
            val muted = awaitRevision(2)
            check(muted.pinned && muted.muteUntilMillis in (start + 28_800_000)..(System.currentTimeMillis() + 28_800_000))
            change("归档")
            check(awaitRevision(3).archived)
            tap("已归档")
            waitFor(hasContentDescription("免打扰"))
            change("移出归档")
            check(!awaitRevision(4).archived)
            rule.onNodeWithContentDescription("返回").performClick()
            change("取消免打扰")
            check(awaitRevision(5).muteUntilMillis == 0L)
            change("取消置顶")
            check(!awaitRevision(6).pinned)

            disconnect()
            change("免打扰 8 小时")
            waitFor(hasText("设置待确认"))
            val stale = runBlocking { api.pending(room).single() }
            check(stale.revision == 6L && stale.muteUntilMillis > 0)
            runBlocking {
                peer.withRealtime { check(ConversationChange(room, true, false, 0, 6).submit(it)) }
            }
            blockGateway = false
            val winner = awaitRevision(7)
            check(winner.pinned && !winner.archived && winner.muteUntilMillis == 0L)
            check(runBlocking { api.pending().isEmpty() })
            runBlocking {
                val remote = PersonalSync(context, tablet)
                peer.withRealtime { remote.synchronize(it, requireSnapshot = true) }
                val snapshot = remote.conversationDetails().getValue(room)
                check(snapshot.pinned && snapshot.revision == 7L && snapshot.muteUntilMillis == 0L)
            }
        } finally {
            blockGateway = false
            current.value.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
