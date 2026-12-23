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

class QueuedRoleTest : OfflineGatewayFixture() {
    @Test fun revokeAfterEnqueue() {
        val phase = InstrumentationRegistry.getArguments().getString("offlinePhase")
        assumeTrue(phase != null)
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        fun signal(value: String) = InstrumentationRegistry.getInstrumentation()
            .sendStatus(2, Bundle().apply { putString("boundary", value) })
        val body = "离线排队的群消息"
        val draft = "另一条未发送的草稿"
        fixture { context, name, account, peer ->
            val proof = context.getSharedPreferences("queued-role", 0)
            if (phase == "send") {
                val member = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "成员")) }
                val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主")) }
                val room = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "队列权限", listOf(member.user))) }
                val policy = runBlocking { peer.withRealtime { it.groupPolicy(room) } }
                check(GroupPermission.SEND_MESSAGES in policy.permissions.getValue(MemberRole.MEMBER))
                val model = NativeModel(context, account)
                rule.setContent { NativeApp(model) }
                tap("队列权限")
                waitFor(hasTestTag("message") and isEnabled())
                disconnect(model, includeAccount = false)
                rule.onNodeWithTag("message").performTextInput(body)
                rule.onNodeWithContentDescription("发送").performClick()
                waitFor(hasText("$body · 等待发送"))
                val outbox = MessageOutbox(context, member)
                val pending = runBlocking { outbox.pending().single() }
                check(pending.room == room && pending.text == body)
                check(proof.edit().putString("id", pending.clientId.toString()).commit())
                rule.waitUntil(10000) { model.draft(room).text.isEmpty() }
                rule.onNodeWithTag("message").performTextInput(draft)
                rule.waitUntil(10000) { runBlocking { outbox.drafts()[room]?.content?.contains(draft) == true } }
                // The owner's HTTPS command can still commit while the sender's gateway is disconnected.
                runBlocking {
                    val deny = GroupEdit.Policy(MemberRole.MEMBER, emptySet(), policy.revision)
                    check(peer.groupAdmin(owner).apply(GroupCommand(room, deny)) is GroupResult.Saved)
                    check(outbox.pending().single() == pending)
                }
                signal("queued")
                Thread.sleep(30000)
                error("Expected process termination")
            }
            check(phase == "restore")
            val member = runBlocking { checkNotNull(account.restore()) }
            val outbox = MessageOutbox(context, member)
            val pending = runBlocking { outbox.pending().single() }
            check(pending.clientId.toString() == proof.getString("id", null) && pending.text == body)
            val room = pending.room
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                lateinit var model: NativeModel
                scenario.onActivity { model = ViewModelProvider(it)[NativeModel::class.java] }
                tap("[草稿]")
                waitFor(hasText("$body · 等待发送"))
                check(!model.ui.value.online)
                signal("reconnect")
                waitFor(hasText("当前群角色没有发送消息权限"))
                waitFor(hasText("$body · 未送达（没有发送权限）"))
                rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(draft)
                rule.onNodeWithText("重试").assertDoesNotExist()
                rule.onNodeWithText("移除").assertIsEnabled()
                val failed = FailedMessage(pending, SendRejection.PERMISSION_DENIED)
                val owner = runBlocking {
                    val reader = MessagingClient(context, account, member)
                    reader.resolveFailed(pending.clientId, retry = true)
                    check(outbox.pending().isEmpty() && outbox.failed().single() == failed)
                    reader.restoreInbox()
                    check(runCatching { reader.resolveFailed(pending.clientId, retry = true) }.exceptionOrNull() is IllegalStateException)
                    check(outbox.pending().isEmpty() && outbox.failed().single() == failed)
                    val id = checkNotNull(peer.restore())
                    val current = peer.withRealtime { it.groupPolicy(room) }
                    check(current.permissions.getValue(MemberRole.MEMBER).isEmpty())
                    val allow = GroupEdit.Policy(MemberRole.MEMBER, setOf(GroupPermission.SEND_MESSAGES), current.revision)
                    check(peer.groupAdmin(id).apply(GroupCommand(room, allow)) is GroupResult.Saved)
                    id
                }
                waitFor(hasText("重试") and isEnabled())
                check(model.ui.value.messages.isEmpty() && model.ui.value.failed.single() == failed)
                tap("重试")
                rule.waitUntil(30000) {
                    val state = model.ui.value
                    state.messages.singleOrNull()?.text == body && state.failed.isEmpty() && state.queued.isEmpty()
                }
                rule.onNodeWithTag("message").assertTextContains(draft)
                runBlocking {
                    val history = RoomHistory(context, owner)
                    peer.withRealtime { history.synchronize(it, room) }
                    val received = history.messages(room).single()
                    check(received.sender == member.user && received.id == model.ui.value.messages.single().id && received.text == body)
                    check(outbox.failed().isEmpty() && outbox.pending().isEmpty())
                    check(outbox.drafts()[room]?.content?.contains(draft) == true)
                    account.signOut()
                }
            }
        }
    }
}
