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

class OfflineNamesTest : OfflineGatewayFixture() {
    @Test fun resumeAlias() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        val phase = args.getString("offlinePhase")
        assumeTrue(phase != null)
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        fun signal(value: String) = instrumentation.sendStatus(2, Bundle().apply { putString("boundary", value) })
        val draft = "离线新备注"
        fixture { context, name, account, peer ->
            val proof = context.getSharedPreferences("name-test", 0)
            if (phase == "send") {
                val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "发送端")) }
                val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "断网好友")) }
                runBlocking {
                    val a = account.contacts(owner)
                    val b = peer.contacts(other)
                    a.change(a.prepare(a.state(other.user), ContactAction.REQUEST))
                    b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
                }
                val model = NativeModel(context, account)
                rule.setContent { NativeApp(model) }
                tap("联系人")
                tap("断网好友")
                tap("设置备注")
                waitFor(hasTestTag("edit-value"))
                rule.onNodeWithTag("edit-value").performTextReplacement(draft)
                disconnect(model, includeAccount = true)
                tap("保存")
                waitFor(hasText("继续确认") and isEnabled())
                rule.onNodeWithTag("edit-value").assertTextContains(draft)
                tap("完成")
                val pending = runBlocking { account.nameEdits(owner).pending().single() }
                check(pending.draft == draft && pending.active && pending.baseline.target.id == other.user)
                check(proof.edit().putString("id", pending.operation.toString()).commit())
                signal("queued")
                Thread.sleep(30000)
                error("Expected process termination")
            }
            check(phase == "restore")
            val owner = runBlocking { checkNotNull(account.restore()) }
            val api = account.nameEdits(owner)
            val pending = runBlocking { api.pending().single() }
            check(pending.operation.toString() == proof.getString("id", null) && pending.draft == draft)
            ActivityScenario.launch(MainActivity::class.java).use { scenario ->
                lateinit var model: NativeModel
                scenario.onActivity { model = ViewModelProvider(it)[NativeModel::class.java] }
                rule.waitUntil(10000) { model.ui.value.id == owner }
                check(!model.ui.value.online && runBlocking { api.pending().single() } == pending)
                signal("reconnect")
                rule.waitUntil(30000) { model.ui.value.online && runBlocking { api.pending().isEmpty() } }
                val saved = runBlocking { api.read(pending.baseline.target) }
                check(saved.name == draft && saved.revision == 1L)
                tap("联系人")
                waitFor(hasText(draft))
                runBlocking { account.signOut() }
            }
        }
    }
}
