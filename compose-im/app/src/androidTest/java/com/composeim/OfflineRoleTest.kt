package com.composeim

import android.os.Bundle
import androidx.compose.ui.test.*
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class OfflineRoleTest : OfflineGatewayFixture() {
    @Test fun recoverRestrictedDraft() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        val phase = args.getString("offlinePhase")
        assumeTrue(phase != null)
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        fun signal(value: String) = instrumentation.sendStatus(2, Bundle().apply { putString("boundary", value) })
        val draft = "恢复群权限后再发送"
        fun denied() {
            waitFor(hasText("当前群角色没有发送消息权限"))
            rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(draft)
            for (label in listOf("发送", "发送附件", "录制语音", "表情包"))
                rule.onNodeWithContentDescription(label).assertIsNotEnabled()
        }
        fixture { context, name, account, peer ->
            if (phase == "send") {
                val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "成员")) }
                val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主")) }
                val room = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "离线角色测试", listOf(viewer.user))) }
                val model = NativeModel(context, account)
                rule.setContent { NativeApp(model) }
                tap("离线角色测试")
                waitFor(hasTestTag("message") and isEnabled())
                rule.onNodeWithTag("message").performTextInput(draft)
                val outbox = MessageOutbox(context, viewer)
                rule.waitUntil(10000) { runBlocking { outbox.drafts()[room]?.content?.contains(draft) == true } }
                runBlocking {
                    val original = peer.withRealtime { it.groupPolicy(room) }
                    val revoke = GroupEdit.Policy(MemberRole.MEMBER, emptySet(), original.revision)
                    check(peer.groupAdmin(owner).apply(GroupCommand(room, revoke)) is GroupResult.Saved)
                }
                denied()
                disconnect(model, includeAccount = true)
                rule.onNodeWithContentDescription("返回").performClick()
                tap("[草稿]")
                denied()
                check(runBlocking { outbox.pending().isEmpty() })
                signal("queued")
                Thread.sleep(30000)
                error("Expected process termination")
            }
            check(phase == "restore")
            val viewer = runBlocking { checkNotNull(account.restore()) }
            val outbox = MessageOutbox(context, viewer)
            val room = runBlocking { outbox.drafts().keys.single() }
            val feed = MessagingClient(context, account, viewer)
            runBlocking {
                feed.restoreInbox()
                check(feed.state.value.rooms.single { it.entry.room == room }.details.groupRoleRestricted)
                check(runCatching { feed.send(room, draft) }.exceptionOrNull() is IllegalStateException)
                check(outbox.pending().isEmpty())
            }
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                lateinit var model: NativeModel
                scenario.onActivity { model = ViewModelProvider(it)[NativeModel::class.java] }
                tap("[草稿]")
                denied()
                check(!model.ui.value.online && model.ui.value.selected == room)
                signal("reconnect")
                rule.waitUntil(30000) { model.ui.value.online }
                denied()
                runBlocking {
                    val owner = checkNotNull(peer.restore())
                    val latest = peer.withRealtime { it.groupPolicy(room) }
                    check(latest.permissions.getValue(MemberRole.MEMBER).isEmpty())
                    val grant = GroupEdit.Policy(MemberRole.MEMBER, setOf(GroupPermission.SEND_MESSAGES), latest.revision)
                    check(peer.groupAdmin(owner).apply(GroupCommand(room, grant)) is GroupResult.Saved)
                }
                waitFor(hasTestTag("message") and isEnabled())
                rule.onNodeWithTag("message").assertTextContains(draft)
                rule.onNodeWithContentDescription("发送").performClick()
                rule.waitUntil(30000) {
                    model.ui.value.messages.count { it.text == draft && it.sender == viewer.user } == 1 &&
                        runBlocking { outbox.pending().isEmpty() }
                }
                runBlocking {
                    feed.restoreInbox()
                    check(feed.state.value.rooms.single { it.entry.room == room }.details.allowsSending)
                    account.signOut()
                }
            }
        }
    }
}
