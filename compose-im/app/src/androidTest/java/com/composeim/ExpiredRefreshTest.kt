package com.composeim

import android.app.job.JobScheduler
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class ExpiredRefreshTest : GatewayUiFixture() {
    @Test fun terminalRefreshResetsWorkspace() = fixture { context, name, account, peer ->
        val login = "user_$name"
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn(login, password, Registration("id$name", "原账号")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试好友")) }
        val room = runBlocking {
            val a = account.contacts(owner)
            val b = peer.contacts(other)
            a.change(a.prepare(a.state(other.user), ContactAction.REQUEST))
            b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
            a.openDirectRoom(ContactCommand(owner.user, other.user, null, 0))
        }
        val model = NativeModel(context, account, background = true)
        val queue = MessageOutbox(context, owner)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            waitFor(hasTestTag("message"))
            blockGateway = true
            checkNotNull(gateway.get()).close()
            rule.waitUntil(15000) { !model.ui.value.online }
            rule.onNodeWithTag("message").performTextInput("仅原设备可见")
            rule.onNodeWithContentDescription("发送").performClick()
            waitFor(hasText("仅原设备可见 · 等待发送"))
            rule.onNodeWithTag("message").performTextInput("原设备临时草稿")
            rule.waitUntil(10000) { runBlocking { queue.drafts().containsKey(room) } }
            val sent = runBlocking { queue.pending().single() }
            check(DeliveryJobs.schedule(context, owner))
            // Only the isolated edge triggers access renewal. The account service checks its own expired session.
            rule.runOnUiThread { model.devices() }
            waitFor(hasText("登录已失效，请重新登录。"))
            rule.onNodeWithText("账号或密码不正确").assertDoesNotExist()
            val state = model.ui.value
            check(state.id == null && !state.online && state.rooms.isEmpty() && state.selected == null)
            check(state.messages.isEmpty() && state.queued.isEmpty() && state.profile == null && state.devices.isEmpty())
            check(context.getSystemService(JobScheduler::class.java).getPendingJob(DeliveryJobs.ID) == null)
            check(runBlocking { account.restore() } == null && account.sessionRejected)
            check(runBlocking { queue.pending().single() == sent && queue.drafts().isEmpty() })
            check(runBlocking { peer.devices(other).list().single().current })
            blockGateway = false
            tap("注册")
            enter("account", "new_$name")
            enter("password", UUID.randomUUID().toString())
            enter("handle", "alt$name")
            enter("name", "切换账号")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(25000) { model.ui.value.online }
            val replacement = checkNotNull(model.ui.value.id)
            check(replacement.user != owner.user && replacement.device != owner.device)
            check(!account.sessionRejected && model.ui.value.rooms.isEmpty() && model.ui.value.people.isEmpty())
            check(runBlocking { MessageOutbox(context, replacement).pending().isEmpty() })
            check(!model.hasDraft(room))
            rule.runOnUiThread { model.signOut() }
            waitFor(hasText("欢迎回来"))
            rule.onNodeWithText("登录已失效，请重新登录。").assertDoesNotExist()
            enter("account", login)
            enter("password", password)
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            val restored = checkNotNull(model.ui.value.id)
            check(restored.user == owner.user && restored.device != owner.device && !account.sessionRejected)
            check(runBlocking { account.devices(restored).list().single().current })
            rule.runOnUiThread { model.open(room) }
            waitFor(hasTestTag("message"))
            rule.onNodeWithTag("message").assertTextContains("")
            rule.onNodeWithText("仅原设备可见", substring = true).assertDoesNotExist()
            check(runBlocking { MessageOutbox(context, restored).pending().isEmpty() && queue.pending().single() == sent })
            check(runBlocking {
                val history = RoomHistory(context, other)
                peer.withRealtime { history.synchronize(it, room) }
                history.messages(room).none { it.text == sent.text }
            })
            rule.runOnUiThread { model.signOut() }
            waitFor(hasText("欢迎回来"))
            rule.onNodeWithText("登录已失效，请重新登录。").assertDoesNotExist()
        } finally {
            blockGateway = false
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
