package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.io.IOException
import java.net.Socket
import java.net.URL
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.runBlocking
import org.junit.Test

class MessageEditTest : GatewayUiFixture() {
    private val sockets = CopyOnWriteArrayList<Socket>()
    @Volatile private var offline = false
    override fun trackAccountSocket(socket: Socket) {
        sockets.add(socket)
        if (offline) {
            socket.close()
            throw IOException("Account transport interrupted")
        }
    }

    @Test fun retainedDraftConflictAndWithdrawal() = fixture { context, name, account, peer ->
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "小林")) }
        val args = InstrumentationRegistry.getArguments()
        val tablet = AccountClient.create(context, URL("https://LOCALHOST:" + args.getString("accountPort")),
            "localhost", args.getString("gatewayPort")!!.toInt(), AccountClient.realtimeSocketFactory(arrayOf(trustManager())))
        try {
            val second = runBlocking { tablet.signIn("user_$name", password) }
            check(second.user == owner.user && second.device != owner.device)
            val member = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "小方")) }
            val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "项目讨论", listOf(member.user))) }
            val queue = MessageOutbox(context, owner)
            val original = "明天上午开会"
            runBlocking { account.withRealtime { check(queue.deliver(it, queue.enqueue(room, original)) is Delivery.Sent) } }
            val history = RoomHistory(context, member)
            fun read() = runBlocking {
                peer.withRealtime { history.synchronize(it, room) }
                history.messages(room).single()
            }
            val first = read()
            fun remote(revision: Long, change: MessageChange) = runBlocking {
                val command = Mutation(owner.user, room, first.id, revision, change)
                check(tablet.mutations(second).submit(command) is MutationResult.Committed)
            }
            val model = NativeModel(context, account)
            withMainActivity(context, model) { scenario ->
                fun field() = rule.onNodeWithTag("edit-value")
                fun open(text: String) {
                    waitFor(hasText(text))
                    rule.onNodeWithText(text).performTouchInput { longClick() }
                    tap("编辑")
                    waitFor(hasTestTag("edit-value"))
                    field().assertTextContains(text)
                    rule.onNodeWithText("保存").assertIsNotEnabled()
                }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                open(original)
                field().performTextReplacement("   ")
                rule.onNodeWithText("保存").assertIsNotEnabled()
                val full = "群".repeat(1364) + "📢"
                field().performTextReplacement(full + "a")
                rule.onNodeWithText("4097 / 4096 字节").assertExists()
                rule.onNodeWithText("保存").assertIsNotEnabled()
                field().performTextReplacement(full)
                rule.onNodeWithText("保存").assertIsEnabled()
                val draft = "我的草稿，周三下午三点开会"
                field().performTextReplacement(draft)
                scenario.recreate()
                waitFor(hasTestTag("edit-value"))
                field().assertTextContains(draft)
                val other = "另一台设备改到周四"
                remote(first.revision, MessageChange.Edit(other))
                waitFor(hasText("放弃草稿并刷新"))
                check(automation.setRotation(UiAutomation.ROTATION_FREEZE_90))
                rule.waitUntil(15000) { context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE }
                waitFor(hasText("放弃草稿并刷新"))
                field().assertTextContains(draft)
                rule.onNodeWithText("保存").assertDoesNotExist()
                rule.onNodeWithText("放弃草稿并刷新").assertIsDisplayed()
                automation.waitForIdle(500, 5000)
                capture("message-edit-conflict")
                check(read().text == other)
                tap("放弃草稿并刷新")
                field().assertTextContains(other)
                rule.onNodeWithText("保存").assertIsNotEnabled()
                check(automation.setRotation(UiAutomation.ROTATION_FREEZE_0))
                rule.waitUntil(15000) { context.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT }
                waitFor(hasTestTag("edit-value"))
                field().performTextReplacement("  $draft  ")
                blockGateway = true
                gateway.get()?.close()
                rule.waitUntil(25000) { !model.ui.value.online }
                waitFor(hasText("恢复连接后可保存。"))
                rule.onNodeWithText("保存").assertIsNotEnabled()
                field().assertTextContains("  $draft  ")
                blockGateway = false
                rule.waitUntil(45000) { model.ui.value.online }
                offline = true
                sockets.forEach { it.close() }
                tap("保存")
                rule.waitUntil(20000) { model.ui.value.messageEdit?.let { !it.saving && it.pending != null } == true }
                val originalCommand = checkNotNull(model.ui.value.messageEdit?.pending)
                offline = false
                scenario.recreate()
                waitFor(hasText("核对结果"))
                field().assertTextContains("  $draft  ")
                tap("核对结果")
                waitFor(hasText("编辑未生效，请核对最新消息后重试。"))
                field().assertTextContains("  $draft  ")
                check(runBlocking { account.mutations(owner).submit(originalCommand) } == MutationResult.Rejected("closed"))
                check(read().text == other)
                tap("保存")
                rule.waitUntil(25000) { model.ui.value.messageEdit == null && model.ui.value.messages.singleOrNull()?.text == draft }
                val saved = read()
                check(saved.text == draft && saved.revision == first.revision + 2)
                open(draft)
                field().performTextReplacement("不再保留")
                val mine = RoomHistory(context, owner)
                rule.waitUntil(5000) { runBlocking { mine.savedEdits(room).singleOrNull()?.text == "不再保留" } }
                remote(saved.revision, MessageChange.Withdraw)
                waitFor(hasText("消息已撤回"))
                rule.onNodeWithTag("edit-value").assertDoesNotExist()
                check(model.ui.value.messageEdit == null && read().withdrawn)
                check(runBlocking { mine.savedEdits(room).isEmpty() })
            }
        } finally {
            blockGateway = false
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            offline = false
            runBlocking { tablet.signOut(); account.signOut() }
        }
    }
}
