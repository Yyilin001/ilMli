package com.composeim

import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.*
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.*
import com.composeim.client.Registration
import org.junit.Rule
import org.junit.Test

class SignInTest {
    @get:Rule val rule = createComposeRule()

    @Test fun incompleteFormsGiveFeedbackAndSwitchModesWithoutSubmitting() {
        var recoveryCount = 0
        val busy = mutableStateOf(false)
        val configured = mutableStateOf(true)
        rule.setContent {
            MaterialTheme {
                SignIn(busy.value, configured.value, false, { _, _, _ -> error("invalid input submitted") }, { recoveryCount++ })
            }
        }
        val submit = rule.onNodeWithTag("submit")
        val loginError = rule.onNodeWithText("请输入账号和密码。")
        val registrationError = rule.onNodeWithText("请输入账号、密码、公开 ID 和显示名称。")
        submit.performScrollTo().performClick()
        loginError.assertIsDisplayed()
        rule.onNodeWithText("注册").performScrollTo().performClick()
        loginError.assertDoesNotExist()
        submit.performScrollTo().performClick()
        registrationError.assertIsDisplayed()
        rule.onNodeWithTag("account").performTextInput("alice")
        registrationError.assertDoesNotExist()
        rule.onNodeWithTag("password").performScrollTo().performTextInput("abcdefghijkl")
        rule.onNodeWithContentDescription("显示密码").performScrollTo().performClick()
        rule.onNodeWithText("通过恢复码找回账号").performScrollTo().performClick()
        rule.onNodeWithContentDescription("显示密码").assertExists()
        rule.runOnIdle { check(recoveryCount == 1) }
        rule.onNodeWithTag("handle").performScrollTo().performTextInput("@")
        rule.onNodeWithTag("name").performScrollTo().performTextInput("小林")
        submit.performScrollTo().performClick()
        registrationError.assertIsDisplayed()
        rule.onNodeWithText("登录").performScrollTo().performClick()
        registrationError.assertDoesNotExist()
        rule.onNodeWithTag("name").assertDoesNotExist()
        rule.onNodeWithTag("account").assertTextContains("alice")
        rule.runOnIdle { busy.value = true }
        submit.assertIsNotEnabled()
        rule.onNodeWithText("通过恢复码找回账号").assertIsNotEnabled()
        rule.runOnIdle { busy.value = false; configured.value = false }
        submit.assertIsNotEnabled()
        rule.onNodeWithText("通过恢复码找回账号").assertIsNotEnabled()
    }

    @Test fun largeTextRegistrationAndRestore() {
        val restore = StateRestorationTester(rule)
        val submitted = mutableListOf<Registration?>()
        restore.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 1.8f),
                LocalLayoutDirection provides LayoutDirection.Rtl) {
                MaterialTheme(colorScheme = darkColorScheme()) {
                    SignIn(false, true, false, { _, _, registration -> submitted.add(registration) }, {})
                }
            }
        }
        rule.onNodeWithText("注册").performScrollTo().performClick()
        fun field(tag: String) = rule.onNodeWithTag(tag).performScrollTo()
        field("account").performTextInput("test")
        field("account").performImeAction()
        field("password").assertIsFocused().performTextInput("abcdefghijkl")
        rule.onNodeWithContentDescription("显示密码").performScrollTo().performClick()
        rule.onNodeWithContentDescription("隐藏密码").assertExists()
        restore.emulateSavedInstanceStateRestore()
        field("account").assertTextContains("test")
        rule.onNodeWithContentDescription("显示密码").assertExists()
        field("password").performTextInput("short")
        field("password").performImeAction()
        field("handle").assertIsFocused().performTextInput("@example")
        field("handle").performImeAction()
        field("name").assertIsFocused().performTextInput("小林")
        field("name").performImeAction()
        rule.onNodeWithText("密码需为 12 到 1024 字节，不能包含空字符。").assertIsDisplayed()
        check(submitted.isEmpty())
        field("password").performTextReplacement("abcdefghijkl")
        rule.onNodeWithText("注册后请", substring = true).performScrollTo().assertIsDisplayed()
        field("name").performClick().performImeAction()
        rule.runOnIdle { check(submitted.single() == Registration("example", "小林")) }
        field("submit").performClick()
        rule.onNodeWithText("请输入账号、密码、公开 ID 和显示名称。").assertIsDisplayed()
        rule.runOnIdle { check(submitted.size == 1) }
    }

    @Test fun expandedLoginAndRecovery() {
        var recovered = false
        var submitted = false
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(.8f, 1f)) {
                MaterialTheme {
                    SignIn(false, true, true, { account, password, registration ->
                        check(account == "alice" && password == "valid-password" && registration == null)
                        submitted = true
                    }, { recovered = true })
                }
            }
        }
        rule.onNodeWithText("离线恢复码与登录设备管理").assertIsDisplayed()
        rule.onNodeWithText("登录已失效，请重新登录。").assertIsDisplayed()
        rule.onNodeWithText("通过恢复码找回账号").performScrollTo().performClick()
        rule.onNodeWithTag("account").performTextInput("alice")
        rule.onNodeWithTag("password").performTextInput("valid-password")
        rule.onNodeWithTag("password").performImeAction()
        rule.runOnIdle { check(recovered && submitted) }
        val password = rule.onNodeWithTag("password")
        check(password.fetchSemanticsNode().config[SemanticsProperties.EditableText].text.isEmpty())
        rule.onNodeWithTag("submit").performScrollTo().assertIsDisplayed().performClick()
        val feedback = rule.onNodeWithText("请输入账号和密码。")
        rule.waitUntil(5000) { feedback.isDisplayed() }
        rule.onNodeWithText("登录已失效，请重新登录。").assertDoesNotExist()
    }
}
