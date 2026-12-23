package com.composeim

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.app.UiAutomation
import android.content.res.Configuration
import android.view.accessibility.AccessibilityWindowInfo
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.net.URL
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class NameRotationTest : GatewayUiFixture() {
    private val sockets = CopyOnWriteArrayList<Socket>()
    @Volatile private var interruptHttp = false
    override fun trackAccountSocket(socket: Socket) {
        sockets.add(socket)
        if (interruptHttp) {
            socket.close()
            throw java.io.IOException("Test account connection interrupted")
        }
    }

    @Test fun editAndClearNames() = fixture { context, name, account, peer ->
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val flags = automation.serviceInfo.flags
        val password = UUID.randomUUID().toString()
        val owner = runBlocking { account.signIn("user_$name", password, Registration("id$name", "群主")) }
        val tablet = AccountClient.create(context, URL(BuildConfig.ACCOUNT_BASE.replace("localhost", "LOCALHOST")),
            "localhost", BuildConfig.GATEWAY_PORT, AccountClient.realtimeSocketFactory(arrayOf(trustManager())))
        val second = runBlocking { tablet.signIn("user_$name", password) }
        check(second.user == owner.user && second.device != owner.device)
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试好友")) }
        val room = runBlocking {
            val a = account.contacts(owner)
            val b = peer.contacts(other)
            a.change(a.prepare(a.state(other.user), ContactAction.REQUEST))
            b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
            account.groups(owner).create(GroupCreation(owner.user, "名称测试群", listOf(other.user)))
        }
        val model = NativeModel(context, account)
        try {
            automation.serviceInfo = automation.serviceInfo.apply {
                this.flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            }
            withMainActivity(context, model) { scenario ->
                fun keyboard(visible: Boolean) = rule.waitUntil(10000) {
                    automation.windows.any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD } == visible
                }
                fun rotateTwice(matcher: SemanticsMatcher) {
                    for ((rotation, direction) in listOf(
                        UiAutomation.ROTATION_FREEZE_90 to Configuration.ORIENTATION_LANDSCAPE,
                        UiAutomation.ROTATION_FREEZE_0 to Configuration.ORIENTATION_PORTRAIT
                    )) {
                        var before: MainActivity? = null
                        scenario.onActivity { before = it }
                        check(automation.setRotation(rotation))
                        rule.waitUntil(15000) {
                            before?.isDestroyed == true && context.resources.configuration.orientation == direction
                        }
                        waitFor(matcher)
                        rule.onNode(matcher).assertIsDisplayed()
                    }
                }
                fun edit(value: String, changeElsewhere: (() -> Unit)? = null) {
                    val field = hasTestTag("edit-value")
                    waitFor(field)
                    rule.onNode(field).performClick()
                    keyboard(true)
                    rule.onNode(field).performTextReplacement("群".repeat(27))
                    rule.onNodeWithText("保存").assertIsNotEnabled()
                    rule.onNode(field).performTextReplacement(value)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                    keyboard(false)
                    rotateTwice(field and hasText(value))
                    if (changeElsewhere != null) {
                        changeElsewhere()
                        rule.onNodeWithText("保存").assertIsEnabled().performClick()
                        waitFor(hasText("其他设备已修改名称，请先读取最新值。"))
                        rule.onNodeWithText("保存").assertIsNotEnabled()
                        rule.onNode(field).assertTextContains(value)
                        val conflict = runBlocking { account.nameEdits(owner).pending().single() }
                        check(conflict.phase == NamePhase.CONFLICT && conflict.draft == value)
                        check(runBlocking { tablet.nameEdits(second).pending().isEmpty() })
                        tap("完成")
                        if (conflict.baseline.target.kind == NameKind.ALIAS) {
                            waitFor(hasText("远端修改"))
                            tap("远端修改")
                            tap("设置备注")
                        } else tap("我的群昵称")
                        waitFor(field and hasText(value))
                        rule.onNodeWithText("保存").assertIsNotEnabled()
                        tap("读取最新值（保留输入）")
                        waitFor(hasText("服务器最新值为「远端修改」，确认后可重新保存。"))
                        rule.onNode(field).assertTextContains(value)
                    }
                    rule.onNodeWithText("保存").assertIsEnabled().performClick()
                    rule.waitUntil(5000) { rule.onAllNodes(field).fetchSemanticsNodes().isEmpty() }
                }
                tap("联系人")
                tap("测试好友")
                tap("设置备注")
                edit("私有备注") {
                    val aliases = tablet.aliases(second)
                    runBlocking { aliases.update(AliasChange(aliases.read(other.user), "远端修改")) }
                }
                tap("私有备注")
                tap("设置备注")
                edit("")
                waitFor(hasText("测试好友"))
                check(runBlocking { account.aliases(owner).read(other.user).remark == null })
                tap("消息")
                tap("名称测试群")
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                for (nameEdit in listOf("我的新昵称", "")) {
                    waitFor(hasText("我的群昵称") and isEnabled())
                    rule.onNodeWithText("我的群昵称").performClick()
                    if (nameEdit.isEmpty()) edit(nameEdit) else edit(nameEdit) {
                        val names = tablet.nicknames(second)
                        runBlocking { names.update(NicknameChange(names.read(room), "远端修改")) }
                    }
                    rule.waitUntil(10000) { model.ui.value.nickname?.name.orEmpty() == nameEdit }
                    check(runBlocking { account.nicknames(owner).read(room).name.orEmpty() == nameEdit })
                }
                // Keep realtime connected. Only the scheduled HTTP retry can finish this edit.
                tap("我的群昵称")
                waitFor(hasTestTag("edit-value"))
                rule.onNodeWithTag("edit-value").performTextReplacement("断线重试")
                val before = runBlocking { tablet.nicknames(second).read(room) }
                interruptHttp = true
                try {
                    sockets.forEach { it.close() }
                    tap("保存")
                    waitFor(hasText("继续确认") and isEnabled())
                    check(model.ui.value.online)
                    check(runBlocking { account.nameEdits(owner).pending().single().active })
                    check(runBlocking { tablet.nicknames(second).read(room) } == before)
                } finally {
                    interruptHttp = false
                }
                rule.waitUntil(20000) { model.ui.value.nickname?.name == "断线重试" }
                check(model.ui.value.online && model.ui.value.nameEditor == null)
                val saved = runBlocking { tablet.nicknames(second).read(room) }
                check(saved.name == "断线重试" && saved.revision == checkNotNull(before.revision) + 1)
                check(runBlocking { account.nameEdits(owner).pending().isEmpty() })
                tap("关闭")
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            automation.serviceInfo = automation.serviceInfo.apply { this.flags = flags }
            runBlocking { tablet.signOut(); account.signOut() }
        }
    }
}
