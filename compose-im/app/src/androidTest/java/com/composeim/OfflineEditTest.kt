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

class OfflineEditTest : OfflineGatewayFixture() {
    @Test fun recoverEdits() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val phase = InstrumentationRegistry.getArguments().getString("offlinePhase")
        assumeTrue(phase != null)
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        fun signal(value: String) = instrumentation.sendStatus(2, Bundle().apply { putString("boundary", value) })
        val draft = "  未发送的修改  "
        val committed = "已经生效"
        val retry = "  需要核对  "
        val fourth = "等待撤回"
        fun withdraw() {
            waitFor(hasText(fourth))
            rule.onNodeWithText(fourth).performTouchInput { longClick() }
            tap("撤回")
            tap("确认")
        }
        fixture { context, name, account, peer ->
            val proof = context.getSharedPreferences("edit-test", 0)
            if (phase == "send") {
                val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "发送端")) }
                val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接收端")) }
                val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "编辑恢复", listOf(other.user))) }
                val feed = MessagingClient(context, account, owner)
                val queue = MessageOutbox(context, owner)
                runBlocking {
                    account.withRealtime { session ->
                        for (text in listOf("第一条", "第二条", "第三条", fourth))
                            check(queue.deliver(session, queue.enqueue(room, text)) is Delivery.Sent)
                        feed.history.synchronize(session, room)
                    }
                }
                // Reproduce termination after the server commits but before the client clears its proof.
                val row = runBlocking { feed.history.messages(room).single { it.text == "第二条" } }
                val sent = Mutation(owner.user, room, row.id, row.revision, MessageChange.Edit(committed))
                runBlocking {
                    check(feed.saveEdit(room, SavedMessageEdit(row.id, row.revision, committed, sent)))
                    check(account.mutations(owner).submit(sent) is MutationResult.Committed)
                }
                val model = NativeModel(context, account)
                rule.setContent { NativeApp(model) }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                fun change(original: String, text: String) {
                    waitFor(hasText(original))
                    rule.onNodeWithText(original).performTouchInput { longClick() }
                    tap("编辑")
                    waitFor(hasTestTag("edit-value"))
                    rule.onNodeWithTag("edit-value").performTextReplacement(text)
                }
                change("第一条", retry)
                interruptAccount()
                tap("保存")
                rule.waitUntil(20000) { model.ui.value.messageEdit?.let { !it.saving && it.pending != null } == true }
                val pending = checkNotNull(model.ui.value.messageEdit?.pending)
                tap("关闭")
                withdraw()
                rule.waitUntil(20000) { model.ui.value.withdrawals.size == 1 }
                val withdrawal = model.ui.value.withdrawals.single()
                check(withdrawal.change == MessageChange.Withdraw && withdrawal.revision == 1L)
                change("第三条", draft)
                rule.waitUntil(10000) { runBlocking { feed.history.savedEdits(room).size == 3 } }
                check(proof.edit().putString("room", room.toString()).putString("sent", sent.operation.toString())
                    .putString("withdraw", withdrawal.operation.toString()).putLong("withdrawDeadline", withdrawal.deadline)
                    .putString("retry", pending.operation.toString()).putLong("deadline", pending.deadline).commit())
                disconnect(model, includeAccount = true)
                signal("queued")
                Thread.sleep(30000)
                error("Expected process termination")
            }
            check(phase == "restore")
            val owner = runBlocking { checkNotNull(account.restore()) }
            val member = runBlocking { checkNotNull(peer.restore()) }
            val room = UUID.fromString(proof.getString("room", null))
            val history = RoomHistory(context, owner)
            fun edits() = runBlocking { history.savedEdits(room) }
            val withdrawal = runBlocking { history.pendingWithdrawals(room).single() }
            check(withdrawal.operation.toString() == proof.getString("withdraw", null))
            check(withdrawal.deadline == proof.getLong("withdrawDeadline", 0))
            val checkTag = "check-withdraw-${withdrawal.message}"
            val saved = edits().associateBy { it.text }
            check(saved.size == 3 && saved.getValue(draft).pending == null)
            val pending = checkNotNull(saved.getValue(retry).pending)
            check(pending.operation.toString() == proof.getString("retry", null) && pending.deadline == proof.getLong("deadline", 0))
            check(saved.getValue(committed).pending?.operation.toString() == proof.getString("sent", null))
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                lateinit var model: NativeModel
                scenario.onActivity { model = ViewModelProvider(it)[NativeModel::class.java] }
                rule.waitUntil(15000) { model.ui.value.id == owner && model.ui.value.rooms.any { it.entry.room == room } }
                check(!model.ui.value.online)
                rule.runOnUiThread { model.open(room) }
                waitFor(hasTestTag("saved-edits"))
                waitFor(hasTestTag(checkTag))
                rule.onNodeWithTag(checkTag).assertIsNotEnabled()
                signal("reconnect")
                rule.waitUntil(30000) { model.ui.value.online }
                fun resume(text: String) {
                    val tag = "resume-edit-${saved.getValue(text).message}"
                    waitFor(hasTestTag("saved-edits"))
                    rule.onNodeWithTag("saved-edits").performScrollToNode(hasTestTag(tag))
                    rule.onNodeWithTag(tag).performClick()
                    waitFor(hasTestTag("edit-value"))
                    rule.onNodeWithTag("edit-value").assertTextContains(text)
                }
                waitFor(hasTestTag(checkTag) and isEnabled())
                rule.onNodeWithTag(checkTag).performClick()
                rule.waitUntil(20000) { model.ui.value.withdrawals.isEmpty() }
                check(runBlocking { account.mutations(owner).submit(withdrawal) } == MutationResult.Rejected("closed"))
                check(runBlocking { history.pendingWithdrawals(room).isEmpty() })
                check(model.ui.value.messages.single { it.id == withdrawal.message }.text == fourth)
                resume(committed)
                tap("核对结果")
                rule.waitUntil(20000) { model.ui.value.messageEdit == null && edits().size == 2 }
                resume(retry)
                tap("核对结果")
                waitFor(hasText("编辑未生效，请核对最新消息后重试。"))
                check(runBlocking { account.mutations(owner).submit(pending) } == MutationResult.Rejected("closed"))
                tap("保存")
                rule.waitUntil(20000) { model.ui.value.messageEdit == null && edits().size == 1 }
                withdraw()
                rule.waitUntil(25000) { model.ui.value.messages.any { it.id == withdrawal.message && it.withdrawn } }
                val received = RoomHistory(context, member)
                runBlocking {
                    peer.withRealtime { received.synchronize(it, room) }
                    val messages = received.messages(room)
                    check(messages.single { it.id == withdrawal.message }.let { it.withdrawn && it.revision == 2L })
                    val rows = messages.filterNot { it.withdrawn }.associateBy { it.text }
                    check(rows.size == 3 && rows.getValue("第三条").revision == 1L)
                    check(rows.getValue(retry.trim()).revision == 2L && rows.getValue(committed).revision == 2L)
                }
                resume(draft)
                runBlocking { account.signOut() }
                check(edits().isEmpty())
            }
        }
    }
}
