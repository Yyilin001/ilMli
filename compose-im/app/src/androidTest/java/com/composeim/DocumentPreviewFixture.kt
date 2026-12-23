package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking

abstract class DocumentPreviewFixture : NativeUiFixture() {
    internal fun activityChat(block: DirectChat.(ActivityScenario<MainActivity>, () -> Unit) -> Unit) = fixture { context, name, account, peer ->
        val password = UUID.randomUUID().toString()
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "接收端")) }
        val other = runBlocking {
            val recipient = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "发送端"))
            val contacts = peer.contacts(recipient)
            contacts.change(contacts.prepare(contacts.state(owner.user), ContactAction.REQUEST))
            recipient
        }
        val model = NativeModel(context, account)
        try {
            withMainActivity(context, model) { scenario ->
                tap("联系人")
                acceptOnlyRequest()
                waitFor(hasContentDescription("发消息"))
                rule.onNodeWithContentDescription("发消息").performClick()
                waitFor(hasTestTag("message"))
                val room = checkNotNull(model.ui.value.selected)
                val chat = DirectChat(context, name, account, peer, model, other, owner, room, password)
                chat.block(scenario) {
                    var old: MainActivity? = null
                    scenario.onActivity { old = it }
                    check(automation.setRotation(UiAutomation.ROTATION_FREEZE_90))
                    rule.waitUntil(15000) {
                        old?.isDestroyed == true && context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
                    }
                }
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            runBlocking { account.signOut() }
        }
    }

    protected fun savedCopy(fileName: String, type: String, bytes: ByteArray, action: String,
        verify: () -> Unit) = directChat {
        val text = "收藏的文档"
        val id = runBlocking {
            val file = peer.resources(sender).upload(AttachmentUpload(room, fileName, type), bytes)
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, text, listOf(file))
            peer.withRealtime { (outbox.deliver(it, item) as Delivery.Sent).message }
        }
        val bubble = hasText(text) and hasClickAction()
        waitFor(bubble)
        val row = model.ui.value.messages.single { it.id == id }
        rule.onNode(bubble).performSemanticsAction(SemanticsActions.OnLongClick)
        tap("收藏")
        waitFor(hasText("已收藏"))
        tap(action)
        verify()
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        rule.waitUntil(20000) { model.ui.value.messages.any { it.id == id && it.withdrawn } }
        rule.waitForIdle()
        rule.onNodeWithText("关闭预览").assertDoesNotExist()
        rule.onNodeWithContentDescription("返回").performClick()
        tap("我的")
        tap("收藏")
        tap(text)
        waitFor(hasText("收藏详情"))
        tap(action)
        verify()
        tap("关闭预览")
        waitFor(hasText("收藏详情"))
    }
}
