package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class GroupCreationTest : GatewayUiFixture() {
    @Test fun createAndCancel() = fixture { context, name, account, peer ->
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群成员")) }
        val model = NativeModel(context, account)
        val api = account.groupCreations(owner)
        try {
            withMainActivity(context, model) { scenario ->
                fun createForm() {
                    waitFor(hasText("  发起群聊"))
                    tap("  发起群聊")
                    waitFor(hasTestTag("group-name"))
                }
                fun created(expected: Set<UUID>) {
                    rule.waitUntil(25000) { model.ui.value.selected != null }
                    val room = checkNotNull(model.ui.value.selected)
                    waitFor(hasContentDescription("群成员"))
                    rule.onNodeWithContentDescription("群成员").performClick()
                    rule.waitUntil(20000) { model.ui.value.roster?.room == room }
                    check(model.ui.value.roster?.roles?.keys == expected)
                    tap("关闭")
                    check(runBlocking { api.pending() == null })
                    waitFor(hasContentDescription("返回"))
                    rule.onNodeWithContentDescription("返回").performClick()
                }
                rule.waitUntil(20000) { model.ui.value.online }
                tap("联系人")
                createForm()
                enter("group-name", "独立群聊")
                tap("创建")
                created(setOf(owner.user))
                createForm()
                enter("group-name", "待取消群聊")
                blockGateway = true
                gateway.get().close()
                rule.waitUntil(15000) { !model.ui.value.online }
                tap("创建")
                waitFor(hasText("取消建群"))
                val original = checkNotNull(runBlocking { api.pending() })
                tap("取消建群")
                waitFor(hasText("正在核对取消结果"))
                check(runBlocking { api.pending()?.command?.operation } == original.command.operation)
                blockGateway = false
                waitFor(hasText("已取消建群"))
                check(runBlocking { api.pending() } == null)
                tap("取消")
                createForm()
                enter("group-name", "公开身份建群")
                enter("group-handles", "@to$name, to$name")
                rule.onNodeWithTag("group-handles").performImeAction()
                tap("创建")
                waitFor(hasText("成员公开 ID 不能重复"))
                rule.onNodeWithTag("group-handles").performScrollTo().performTextReplacement("@to$name")
                rule.onNodeWithTag("group-handles").performImeAction()
                for ((rotation, orientation) in listOf(
                    UiAutomation.ROTATION_FREEZE_90 to Configuration.ORIENTATION_LANDSCAPE,
                    UiAutomation.ROTATION_FREEZE_0 to Configuration.ORIENTATION_PORTRAIT
                )) {
                    var before: MainActivity? = null
                    scenario.onActivity { before = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) { before?.isDestroyed == true && context.resources.configuration.orientation == orientation }
                    waitFor(hasTestTag("creation-list"))
                    rule.onNodeWithTag("creation-list").performScrollToNode(hasTestTag("group-name"))
                    rule.onNodeWithTag("group-name").assertTextContains("公开身份建群")
                    rule.onNodeWithTag("creation-list").performScrollToNode(hasTestTag("group-handles"))
                    rule.onNodeWithTag("group-handles").assertTextContains("@to$name")
                }
                tap("创建")
                created(setOf(owner.user, other.user))
                rule.waitUntil(15000) { model.ui.value.rooms.size == 2 }
            }
        } finally {
            blockGateway = false
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            runBlocking { account.signOut() }
        }
    }
}
