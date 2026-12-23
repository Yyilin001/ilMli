package com.composeim

import androidx.activity.ComponentActivity
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.onNodeWithContentDescription
import com.composeim.client.TimelineNotice
import kotlinx.collections.immutable.persistentListOf
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.lifecycle.viewModelScope
import java.util.UUID
import kotlinx.coroutines.cancel
import org.junit.Rule
import org.junit.Test

class HistoryBoundaryTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun viewerNoticesAreReadOnlyAndDisappearOnNavigation() {
        val model = NativeModel(rule.activity.application, null)
        val room = UUID.randomUUID()
        val snapshot = mutableStateOf(ClientState(selected = room, notices = persistentListOf(
            TimelineNotice(UUID.randomUUID(), 3, TimelineNotice.Kind.SYSTEM_ACCOUNT_READ_ONLY, 12),
            TimelineNotice(UUID.randomUUID(), 1, TimelineNotice.Kind.DIRECT_MESSAGE_RESTRICTED, 10))))
        val account = rule.onNodeWithContentDescription("系统提示，此系统账号仅用于发送通知")
        val restricted = rule.onNodeWithContentDescription("系统提示，当前无法向此会话发送消息")
        try {
            rule.setContent { ChatRoom(room, snapshot.value, model) {} }
            account.assertIsDisplayed().assertHasNoClickAction()
            restricted.assertIsDisplayed().assertHasNoClickAction()
            rule.runOnIdle { snapshot.value = snapshot.value.copy(selected = UUID.randomUUID()) }
            account.assertDoesNotExist()
            restricted.assertDoesNotExist()
        } finally {
            model.viewModelScope.cancel()
        }
    }

    @Test fun showTrimNoticeOnlyAtTheEndOfTheAffectedRoom() {
        val model = NativeModel(rule.activity.application, null)
        val room = UUID.randomUUID()
        val snapshot = mutableStateOf(ClientState(selected = room, historyIncomplete = true, canLoad = true))
        val notice = rule.onNodeWithText("更早的消息已不可用")
        try {
            rule.setContent { ChatRoom(room, snapshot.value, model) {} }
            rule.onNodeWithText("加载更早消息").assertIsDisplayed()
            notice.assertDoesNotExist()
            rule.runOnIdle { snapshot.value = snapshot.value.copy(canLoad = false) }
            notice.assertIsDisplayed()
            rule.runOnIdle { snapshot.value = snapshot.value.copy(selected = UUID.randomUUID()) }
            notice.assertDoesNotExist()
            rule.runOnIdle { snapshot.value = ClientState(selected = room) }
            notice.assertDoesNotExist()
        } finally {
            model.viewModelScope.cancel()
        }
    }
}
