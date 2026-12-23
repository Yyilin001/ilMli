package com.composeim

import android.os.Bundle
import androidx.compose.ui.test.*
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.net.URL
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class OfflineSendTest : OfflineGatewayFixture() {
    private val body = "断线时发出的消息"
    private val next = "下一条未发送的草稿"

    private fun boundary(value: String) {
        InstrumentationRegistry.getInstrumentation().sendStatus(2, Bundle().apply { putString("boundary", value) })
    }

    @Test fun resumeOutbox() {
        val phase = InstrumentationRegistry.getArguments().getString("offlinePhase")
        assumeTrue(phase != null)
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        if (phase == "send") {
            directChat {
                val tablet = tablet(context)
                val second = runBlocking { tablet.signIn("user_$name", password) }
                check(second.user == owner.user && second.device != owner.device)
                rule.waitUntil(20000) {
                    model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room && it.status is ConversationStatus.Ready }
                }
                disconnect(model, includeAccount = false)
                rule.onNodeWithTag("message").performTextInput(body)
                rule.onNodeWithContentDescription("发送").performClick()
                waitFor(hasText("$body · 等待发送"))
                rule.waitUntil(10000) { model.draft(room).text.isEmpty() }
                rule.onNodeWithTag("message").performTextInput(next)
                val queue = MessageOutbox(context, owner)
                rule.waitUntil(10000) {
                    runBlocking { queue.drafts()[room]?.content?.let { org.json.JSONObject(it).getString("text") } == next }
                }
                val pending = runBlocking { queue.pending().single() }
                check(pending.room == room && pending.text == body && !model.ui.value.online)
                check(context.getSharedPreferences("offline-test", 0).edit()
                    .putString("client", pending.clientId.toString()).commit())
                boundary("queued")
                Thread.sleep(30000)
                error("Expected process termination")
            }
            return
        }

        check(phase == "restore")
        fixture { context, _, account, peer ->
            val owner = runBlocking { checkNotNull(account.restore()) }
            val queue = MessageOutbox(context, owner)
            val pending = runBlocking { queue.pending().single() }
            check(context.getSharedPreferences("offline-test", 0).getString("client", null) == pending.clientId.toString())
            check(pending.text == body)
            val room = pending.room
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                lateinit var model: NativeModel
                scenario.onActivity { model = ViewModelProvider(it)[NativeModel::class.java] }
                check(!model.ui.value.online)
                tap("[草稿]")
                waitFor(hasTestTag("message"))
                rule.onNodeWithTag("message").assertTextContains(next)
                waitFor(hasText("$body · 等待发送"))
                check(!model.ui.value.online && model.ui.value.id == owner && model.ui.value.queued.single() == pending)
                val expired = InstrumentationRegistry.getArguments().getString("expiredSend") == "true"
                if (expired) check(System.currentTimeMillis() > pending.deadline)
                boundary("reconnect")
                if (expired) {
                    waitFor(hasText("$body · 未送达（发送超时）"))
                    val failure = FailedMessage(pending, SendRejection.EXPIRED)
                    check(model.ui.value.failed.single() == failure && model.ui.value.messages.isEmpty())
                    check(runBlocking { queue.failed().single() } == failure)
                    rule.onNodeWithTag("message").assertTextContains(next)
                    tap("重试")
                }
                rule.waitUntil(30000) {
                    val state = model.ui.value
                    state.online && state.selected == room && state.messages.any { it.text == body } &&
                        state.queued.isEmpty() && state.failed.isEmpty()
                }
                val sent = model.ui.value.messages.single()
                check(sent.sender == owner.user)
                runBlocking {
                    check(queue.pending().isEmpty() && queue.failed().isEmpty())
                    for (client in listOf(peer, tablet(context))) {
                        val id = checkNotNull(client.restore())
                        check(if (client === peer) id.user != owner.user else id.user == owner.user && id.device != owner.device)
                        val history = RoomHistory(context, id)
                        client.withRealtime { history.synchronize(it, room) }
                        val row = history.messages(room).single()
                        check(row.id == sent.id && row.sequence == sent.sequence && row.text == body)
                    }
                }
                rule.onNodeWithTag("message").assertTextContains(next)
            }
        }
    }

    private fun tablet(context: android.app.Application) = AccountClient.create(context,
        URL(BuildConfig.ACCOUNT_BASE.replace("localhost", "LOCALHOST")), "localhost", BuildConfig.GATEWAY_PORT,
        AccountClient.realtimeSocketFactory(arrayOf(trustManager())))
}
