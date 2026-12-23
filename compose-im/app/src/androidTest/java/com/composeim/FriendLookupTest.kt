package com.composeim

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.UiAutomation
import android.content.res.Configuration
import android.view.KeyEvent
import android.view.accessibility.AccessibilityWindowInfo
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class FriendLookupTest : NativeUiFixture() {
    @Test fun lookupAfterRotationRequiresNewSearch() = fixture { context, name, account, peer ->
        val me = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "查找测试")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "查找对象")) }
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.uiAutomation
        val flags = automation.serviceInfo.flags
        val model = NativeModel(context, account)
        val handle = "@TO$name"
        try {
            automation.serviceInfo = automation.serviceInfo.apply {
                this.flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            }
            withMainActivity(context, model) { scenario ->
                fun keyboard(visible: Boolean) = rule.waitUntil(10000) {
                    automation.windows.any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD } == visible
                }
                fun rotate(rotation: Int, orientation: Int) {
                    var previous: MainActivity? = null
                    scenario.onActivity { previous = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) { previous?.isDestroyed == true && context.resources.configuration.orientation == orientation }
                    waitFor(hasTestTag("friend-id"))
                    rule.onNodeWithTag("friend-id").assertTextContains(handle)
                    rule.onNodeWithText("查找").assertIsEnabled()
                    rule.onNodeWithText("发送好友申请").assertDoesNotExist()
                    rule.onNodeWithText("查找对象").assertDoesNotExist()
                }
                fun search() {
                    rule.onNodeWithTag("friend-id").performClick()
                    keyboard(true)
                    rule.onNodeWithTag("friend-id").performImeAction()
                    keyboard(false)
                    waitFor(hasText("发送好友申请"))
                    rule.onNodeWithText("发送好友申请").assertIsDisplayed()
                }
                tap("联系人")
                tap("添加好友")
                waitFor(hasTestTag("friend-id"))
                enter("friend-id", handle)
                keyboard(true)
                instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                keyboard(false)
                rule.onNodeWithTag("friend-id").assertTextContains(handle)
                search()
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                search()
                rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                check(runBlocking { peer.contacts(other).state(me.user).relationship == "none" })
                search()
                tap("发送好友申请")
                requestCounts(0, 1)
                check(runBlocking { peer.contacts(other).state(me.user).requestedBy == me.user })
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            automation.serviceInfo = automation.serviceInfo.apply { this.flags = flags }
            runBlocking { account.signOut() }
        }
    }

    @Test fun lookupAtLargeFontScale() = fixture { context, name, account, peer ->
        val me = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "大字测试")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试联系人长名称")) }
        val contacts = peer.contacts(other)
        // Dialogs run in a separate window. Set the emulator configuration and
        // verify the actual text layout instead of overriding only the parent density.
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        fun setting(command: String) = android.os.ParcelFileDescriptor.AutoCloseInputStream(
            automation.executeShellCommand("settings $command")
        ).bufferedReader().use { it.readText().trim() }
        val original = setting("get system font_scale")
        check(original == "null" || original.toFloatOrNull() != null)
        try {
            setting("put system font_scale 1.8")
            rule.waitUntil(10000) { context.resources.configuration.fontScale == 1.8f }
            withMainActivity(context, NativeModel(context, account)) {
                tap("联系人")
                fun lookup(label: String) {
                    tap("添加好友")
                    waitFor(hasTestTag("friend-id"))
                    rule.onNodeWithText("查找").assertIsNotEnabled()
                    enter("friend-id", "@to$name")
                    rule.onNodeWithTag("friend-id").performImeAction()
                    waitFor(hasText(label))
                    val dialog = hasAnyAncestor(isDialog())
                    rule.onNode(dialog and hasText("测试联系人长名称")).performScrollTo().assertIsDisplayed()
                    rule.onNode(dialog and hasText("@to$name") and !hasTestTag("friend-id")).performScrollTo().assertIsDisplayed()
                    val action = rule.onNodeWithText(label)
                    action.assertIsDisplayed().assertHasClickAction()
                    val layouts = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
                    action.performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.GetTextLayoutResult) { it(layouts) }
                    val layout = layouts.single()
                    check(layout.layoutInput.density.fontScale == 1.8f) { "Unexpected font scale ${layout.layoutInput.density.fontScale}" }
                    check(!layout.hasVisualOverflow) { "$label clipped at ${layout.size}, width=${layout.didOverflowWidth}, height=${layout.didOverflowHeight}, " +
                        "lines=${layout.lineCount}, bottom=${layout.getLineBottom(layout.lineCount - 1)}, right=${layout.getLineRight(0)}" }
                }
                lookup("发送好友申请")
                tap("取消")
                waitFor(hasText("暂无联系人"))
                runBlocking {
                    val state = contacts.state(me.user)
                    check(state.relationship == "none")
                    contacts.change(contacts.prepare(state, ContactAction.REQUEST))
                }
                lookup("接受好友申请")
                rule.onNodeWithText("接受好友申请").performTouchInput { click() }
                waitFor(hasContentDescription("发消息"))
                check(runBlocking { contacts.state(me.user).relationship == "accepted" })
            }
        } finally {
            if (original == "null") setting("delete system font_scale") else setting("put system font_scale $original")
            runBlocking { account.signOut() }
        }
    }
}
