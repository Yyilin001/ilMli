package com.composeim

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import com.composeim.search.TextRange
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.collections.immutable.toPersistentList
import kotlinx.coroutines.cancel
import org.junit.Test

class DirectorySearchTest : NativeUiFixture() {
    @Test fun archiveAndBadgeFollowTheSameSnapshot() {
        val model = NativeModel(rule.activity.application, null)
        fun row(index: Long, name: String, unread: Int, archived: Boolean) = Conversation(
            DirectoryEntry(UUID(2, index), ConversationKind.DIRECT, 1, 1),
            ConversationStatus.Ready(unread.toLong(), 0, 0, 0, unread, null),
            ConversationDetails(name = name, archived = archived)
        )
        val first = row(1, "项目组", 33, false)
        val second = row(2, "读书会", 35, false)
        val last = row(3, "周末计划", 51, true)
        val snapshot = mutableStateOf(ClientState(starting = false, online = true,
            roomSections = RoomSections(listOf(first, second, last))))
        try {
            rule.setContent { NativeTheme { Workspace(snapshot.value, model) } }
            rule.onNodeWithText("68", useUnmergedTree = true).assertIsDisplayed()
            rule.onNode(hasText("消息") and isSelectable()).assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "68 条未读"))
            rule.onNodeWithText("周末计划").assertDoesNotExist()
            rule.onNodeWithText("已归档").performClick()
            rule.onNodeWithText("周末计划").assertIsDisplayed()
            rule.onNodeWithText("项目组").assertDoesNotExist()
            rule.runOnIdle {
                val restored = last.copy(details = last.details.copy(archived = false))
                snapshot.value = snapshot.value.copy(roomSections = RoomSections(listOf(restored, first, second)))
            }
            rule.onNodeWithText("暂无会话").assertIsDisplayed()
            rule.onNodeWithContentDescription("返回").performClick()
            rule.onNodeWithText("已归档").assertDoesNotExist()
            rule.onNodeWithText("周末计划").assertIsDisplayed()
            check(rule.onNodeWithText("周末计划").fetchSemanticsNode().boundsInRoot.top <
                rule.onNodeWithText("项目组").fetchSemanticsNode().boundsInRoot.top)
            rule.onNodeWithText("99+", useUnmergedTree = true).assertIsDisplayed()
            rule.onNode(hasText("消息") and isSelectable()).assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "119 条未读"))
        } finally { model.viewModelScope.cancel() }
    }

    @Test fun excerptsUseSourceRangesAndPreserveMaskedText() {
        val prefix = "开头".repeat(110) + "\n👩🏽‍💻 "
        val body = prefix + "ＡＢＣ" + "👨‍👩‍👧‍👦".repeat(145)
        val hit = HistoryHit(UUID(1, 1), UUID(2, 2), body, 0, UUID(3, 3), listOf(TextRange(prefix.length, 3)))
        val excerpt = hit.excerpt(Color.Blue)
        check(excerpt.text == "…👩🏽‍💻 ＡＢＣ" + "👨‍👩‍👧‍👦".repeat(117) + "…")
        val span = excerpt.spanStyles.single()
        check(excerpt.text.substring(span.start, span.end) == "ＡＢＣ")
        val hidden = hit.copy(text = "[隐藏内容]", matches = emptyList()).excerpt(Color.Blue)
        check(hidden.text == "[隐藏内容]" && hidden.spanStyles.isEmpty())
    }

    @Test fun pullsRespectScrollOriginAndSearchTheLocalDirectory() {
        val model = NativeModel(rule.activity.application, null)
        val rooms = (100..131).map { index ->
            val preview = ConversationPreview(UUID(3, index.toLong()), UUID(1, 1), 1, 1, "周末见", 0,
                1780000000000L - (index - 100) * 1000L)
            Conversation(DirectoryEntry(UUID(2, index.toLong()), ConversationKind.GROUP, 1, 1),
                ConversationStatus.Ready(1, 0, 0, 0, 0, preview), ConversationDetails(name = "读书会 $index"))
        }
        val snapshot = mutableStateOf(ClientState(starting = false, online = true, roomSections = RoomSections(rooms)))
        try {
            useAppWindow()
            rule.setContent { NativeTheme { Workspace(snapshot.value, model) } }
            val list = rule.onNodeWithTag("conversation-list")
            val query = rule.onNodeWithTag("query")
            fun pull(target: SemanticsNodeInteraction, portion: Float) {
                target.performTouchInput {
                    swipe(Offset(center.x, height * .18f), Offset(center.x, height * (.18f + portion)), 550)
                }
                rule.waitForIdle()
            }
            waitFor(hasText("读书会 100"))
            capture("android-directory")
            pull(list, .07f)
            query.assertDoesNotExist()
            list.performScrollToIndex(3)
            pull(list, .75f)
            query.assertDoesNotExist()
            list.performScrollToIndex(0)
            pull(list, .65f)
            waitFor(hasTestTag("query"))
            query.assertIsFocused().performTextInput("123")
            waitFor(hasText("读书会 123"))
            rule.onNodeWithText("读书会 100").assertDoesNotExist()
            rule.waitUntil(5000) { rule.onAllNodesWithTag("history-search-loading").fetchSemanticsNodes().isEmpty() }
            capture("android-matches")
            rule.onNodeWithContentDescription("清除搜索").performClick()
            query.assertIsFocused().performTextInput("读书会 １２３")
            waitFor(hasText("读书会 123"))
            rule.runOnIdle {
                snapshot.value = snapshot.value.copy(roomSections = RoomSections(rooms.map {
                    if (it.details.name == "读书会 123") it.copy(details = it.details.copy(archived = true)) else it
                }))
            }
            waitFor(hasText("没有匹配的会话或聊天记录"))
            rule.onNodeWithText("读书会 123").assertDoesNotExist()
            val request = ContactCommand(UUID(1, 1), UUID(1, 2), null, 0)
            rule.runOnIdle {
                snapshot.value = snapshot.value.copy(unresolved = listOf(request, request.copy(action = ContactAction.REQUEST)).toPersistentList())
            }
            query.performTextReplacement("私聊")
            waitFor(hasText("私聊请求待确认"))
            rule.onNodeWithText("继续核对").assertHasClickAction()
            rule.runOnIdle { snapshot.value = snapshot.value.copy(unresolved = kotlinx.collections.immutable.persistentListOf()) }
            waitFor(hasText("没有匹配的会话或聊天记录"))
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasTestTag("conversation-list"))
            rule.runOnIdle { snapshot.value = snapshot.value.copy(roomSections = RoomSections.Empty) }
            waitFor(hasText("暂无会话"))
            pull(list, .65f)
            waitFor(hasTestTag("query"))
            query.assertIsFocused().assert(!hasText("123", substring = true))
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("暂无会话"))
            tap("联系人")
            waitFor(hasTestTag("contacts-list"))
            val contacts = rule.onNodeWithTag("contacts-list")
            val field = rule.onNodeWithTag("contact-search")
            pull(contacts, .07f)
            field.assertIsNotFocused()
            pull(contacts, .65f)
            field.assertIsFocused().performTextInput("123")
            tap("取消")
            field.assertIsNotFocused()
            rule.onNodeWithContentDescription("清除搜索").assertDoesNotExist()
        } finally { model.viewModelScope.cancel() }
    }
}
