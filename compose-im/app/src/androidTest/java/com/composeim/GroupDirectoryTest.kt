package com.composeim

import android.app.UiAutomation
import androidx.test.core.app.ActivityScenario
import android.content.res.Configuration
import android.view.KeyEvent
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.*
import androidx.compose.ui.unit.Density
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.cancel
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class GroupDirectoryTest : GatewayUiFixture() {
    private fun keyboard(scenario: ActivityScenario<MainActivity>, visible: Boolean) {
        rule.waitUntil(10000) {
            var matches = false
            scenario.onActivity {
                val insets = ViewCompat.getRootWindowInsets(it.window.decorView)
                matches = insets?.isVisible(WindowInsetsCompat.Type.ime()) == visible
            }
            matches
        }
    }

    private fun rotateBothWays(scenario: ActivityScenario<MainActivity>, verify: () -> Unit) {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        try {
            for ((rotation, orientation) in listOf(
                UiAutomation.ROTATION_FREEZE_90 to Configuration.ORIENTATION_LANDSCAPE,
                UiAutomation.ROTATION_FREEZE_0 to Configuration.ORIENTATION_PORTRAIT
            )) {
                lateinit var before: MainActivity
                scenario.onActivity { before = it }
                check(automation.setRotation(rotation))
                rule.waitUntil(15000) {
                    before.isDestroyed && before.applicationContext.resources.configuration.orientation == orientation
                }
                verify()
            }
        } finally { automation.setRotation(UiAutomation.ROTATION_UNFREEZE) }
    }

    @Test fun archiveSearchAndChatFilesRestoreTheirOwnState() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "归档成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "归档群主")) }
        val group = runBlocking {
            val id = peer.groups(owner).create(GroupCreation(owner.user, "归档项目", listOf(viewer.user)))
            val sender = MessageOutbox(context, owner)
            peer.withRealtime { check(sender.deliver(it, sender.enqueue(id, "周三会议纪要")) is Delivery.Sent) }
            account.withRealtime {
                check(ConversationChange(id, false, true, 0, 0).submit(it))
                PersonalSync(context, viewer).synchronize(it)
                RoomHistory(context, viewer).synchronize(it, id)
            }
            id
        }
        val model = NativeModel(context, account)
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        fun back() = instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        val target = hasTestTag("conversation-$group")
        try {
            withMainActivity(context, model) { scenario ->
                waitFor(hasText("已归档"))
                rule.onNode(target).assertDoesNotExist()
                rule.onNodeWithContentDescription("搜索").performClick()
                waitFor(hasTestTag("query"))
                rule.onNodeWithTag("query").performClick().performTextInput("归档项目")
                keyboard(scenario, true)
                back()
                keyboard(scenario, false)
                rotateBothWays(scenario) {
                    waitFor(hasTestTag("query"))
                    rule.onNodeWithTag("query").assertTextContains("归档项目")
                    rule.onNodeWithTag("search-room-$group").assertDoesNotExist()
                }
                back()
                waitFor(hasText("已归档"))
                tap("已归档")
                waitFor(target)
                rotateBothWays(scenario) {
                    waitFor(target)
                    rule.onNode(target).assertTextContains("周三会议纪要")
                }
                rule.onNode(target).performClick()
                waitFor(hasTestTag("message"))
                rule.onNodeWithContentDescription("查找聊天记录").performClick()
                val dialog = hasAnyAncestor(isDialog())
                val query = hasTestTag("query") and dialog
                val hit = hasText("周三会议纪要") and dialog and !query
                waitFor(query)
                rule.onNode(query).performTextInput("会议")
                rule.onNode(query).performImeAction()
                waitFor(hit)
                rule.onNode(hit).performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnLongClick)
                tap("只看此成员的消息")
                val byOwner = hasTestTag("clear-history-sender") and dialog
                waitFor(byOwner)
                tap("聊天文件")
                waitFor(hasText("没有匹配的文件"))
                rule.onNode(hasContentDescription("返回") and dialog).performClick()
                waitFor(query)
                rule.onNode(query).assertTextContains("会议")
                waitFor(byOwner)
                waitFor(hit)
                tap("聊天文件")
                waitFor(hasText("没有匹配的文件"))
                rotateBothWays(scenario) { waitFor(hasText("没有匹配的文件")) }
                back()
                waitFor(query)
                rule.onNode(query).assertTextContains("会议")
                waitFor(byOwner)
                waitFor(hit)
                back()
                waitFor(hasTestTag("message"))
                rule.onNode(query).assertDoesNotExist()
                rule.onNodeWithContentDescription("查找聊天记录").performClick()
                waitFor(query)
                rule.onNode(query).assertTextContains("")
                rule.onNode(byOwner).assertDoesNotExist()
                rule.onNode(hit).assertDoesNotExist()
                back()
                waitFor(hasTestTag("message"))
                back()
                waitFor(target)
                back()
                waitFor(hasContentDescription("搜索"))
                rule.onNode(target).assertDoesNotExist()
                rule.onNodeWithText("已归档").assertIsDisplayed()
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun paginationAndLiveRemovalAtLargeFontScale() {
        val model = NativeModel(rule.activity.application, null)
        val rows = (1..103).map { index ->
            Conversation(DirectoryEntry(UUID(0, index.toLong()), ConversationKind.GROUP, 1, 1),
                ConversationStatus.Ready(0, 0, 0, 0, 0, null),
                ConversationDetails(name = "群组 " + index.toString().padStart(3, '0')))
        }
        val current = mutableStateOf(ClientState(roomSections = RoomSections(rows)))
        val pages = mutableIntStateOf(1)
        try {
            rule.setContent {
                val scroll = rememberLazyListState()
                var text by remember { mutableStateOf("") }
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 1.8f)) {
                    MaterialTheme {
                        GroupDirectoryScreen(current.value, model, scroll, text, pages.intValue,
                            { text = it; pages.intValue = 1 }, { pages.intValue++ })
                    }
                }
            }
            fun show(label: String) {
                waitFor(hasTestTag("group-directory"))
                rule.waitUntil(10000) {
                    rule.onAllNodesWithContentDescription("正在读取群组").fetchSemanticsNodes().isEmpty()
                }
                rule.onNodeWithTag("group-directory").performScrollToNode(hasText(label))
                rule.onNodeWithText(label).assertIsDisplayed()
            }
            show("加载更多群组")
            tap("加载更多群组")
            show("群组 074")
            rule.runOnIdle { current.value = current.value.copy(roomSections = RoomSections(rows.filterNot { it == rows[73] })) }
            // Refresh must keep the second page in view without scrolling back to it.
            waitFor(hasText("群组 075"))
            rule.onNodeWithText("群组 075").assertIsDisplayed()
            rule.onNodeWithText("群组 074").assertDoesNotExist()
            show("加载更多群组")
            tap("加载更多群组")
            show("群组 103")
            rule.onNodeWithText("加载更多群组").assertDoesNotExist()
            rule.onNodeWithTag("group-query").performTextReplacement("003")
            rule.onNodeWithTag("group-query").performImeAction()
            waitFor(hasText("群组 003"))
            rule.runOnIdle { check(pages.intValue == 1) }
        } finally { model.viewModelScope.cancel() }
    }

    @Test fun openSearchDropsOnlyRemovedGroup() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "检索成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "检索群主")) }
        val history = RoomHistory(context, viewer)
        val texts = listOf("窗口测试甲", "窗口测试乙")
        val groups = runBlocking {
            val sender = MessageOutbox(context, owner)
            val rooms = texts.mapIndexed { index, text ->
                val room = peer.groups(owner).create(GroupCreation(owner.user, "测试群$index", listOf(viewer.user)))
                peer.withRealtime {
                    if (index == 1) check(sender.deliver(it, sender.enqueue(room, "历史消息。".repeat(50) + "\n👩🏽‍💻 窗口测试旧记录")) is Delivery.Sent)
                    check(sender.deliver(it, sender.enqueue(room, text)) is Delivery.Sent)
                }
                room
            }
            account.withRealtime { session ->
                PersonalSync(context, viewer).synchronize(session)
                rooms.forEach { history.synchronize(session, it) }
            }
            rooms
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.map { it.entry.room }.containsAll(groups) }
            waitFor(hasContentDescription("搜索"))
            rule.onNodeWithContentDescription("搜索").performClick()
            waitFor(hasTestTag("query"))
            rule.onNodeWithTag("query").assertIsFocused().performTextInput("测试群1")
            val titleHit = hasTestTag("search-room-${groups.last()}")
            waitFor(titleHit)
            rule.onNode(titleHit).performClick()
            waitFor(hasTestTag("message"))
            check(model.ui.value.selected == groups.last())
            rule.onNodeWithContentDescription("查找聊天记录").performClick()
            val inSearch = hasAnyAncestor(isDialog())
            rule.onNode(hasTestTag("query") and inSearch).performTextInput("窗口测试乙")
            waitFor(hasText(texts.last()) and inSearch and !hasTestTag("query"))
            rule.onNode(hasText(texts.last()) and inSearch and !hasTestTag("query")).performSemanticsAction(
                androidx.compose.ui.semantics.SemanticsActions.OnLongClick)
            tap("只看此成员的消息")
            waitFor(hasText("已按成员筛选 · 检索群主"))
            rule.onNode(hasContentDescription("返回") and inSearch).performClick()
            waitFor(hasTestTag("message"))
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(titleHit)
            rule.onNodeWithTag("query").assertTextContains("测试群1").performTextReplacement("窗口测试")
            texts.forEach { waitFor(hasText(it)) }
            rule.onNodeWithText("…👩🏽‍💻 窗口测试旧记录").assertDoesNotExist()
            tap("2 条相关记录")
            waitFor(hasText("…👩🏽‍💻 窗口测试旧记录"))
            val excerpt = rule.onNodeWithText("…👩🏽‍💻 窗口测试旧记录").fetchSemanticsNode()
                .config[androidx.compose.ui.semantics.SemanticsProperties.Text].single { it.text == "…👩🏽‍💻 窗口测试旧记录" }
            val span = excerpt.spanStyles.single { it.item.fontWeight == androidx.compose.ui.text.font.FontWeight.Bold }
            check(excerpt.text.substring(span.start, span.end) == "窗口测试")
            rule.onNodeWithTag("query").assertTextContains("窗口测试")
            rule.onNodeWithText(texts.first()).assertDoesNotExist()
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("2 条相关记录"))
            val removed = groups.first()
            runBlocking {
                val revision = peer.withRealtime { peer.groups(owner).members(it, removed).revision }
                check(peer.groupAdmin(owner).apply(GroupCommand(removed,
                    GroupEdit.Moderate(viewer.user, revision))) is GroupResult.Saved)
            }
            rule.waitUntil(25000) { model.ui.value.rooms.none { it.entry.room == removed } }
            waitFor(hasText(texts.last()))
            rule.onNodeWithText(texts.first()).assertDoesNotExist()
            rule.onNodeWithTag("query").assertTextContains("窗口测试")
            tap("2 条相关记录")
            waitFor(hasText("…👩🏽‍💻 窗口测试旧记录"))
            tap(texts.last())
            rule.waitUntil(15000) { model.ui.value.selected == groups.last() && model.ui.value.messages.any { it.text == texts.last() } }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun archivedEmptyGroupsAndLeave() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "测试成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试群主")) }
        val archived = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "Alpha 测试群", listOf(viewer.user))) }
        val second = runBlocking { account.groups(viewer).create(GroupCreation(viewer.user, "中文群", emptyList())) }
        runBlocking {
            account.withRealtime { check(ConversationChange(archived, false, true, 0, 0).submit(it)) }
        }
        val model = NativeModel(context, account)
        try {
            withMainActivity(context, model) { scenario ->
                fun search(query: String) {
                    rule.onNodeWithTag("group-query").performTextReplacement(query)
                    rule.onNodeWithTag("group-query").performImeAction()
                }
                fun directory() {
                    waitFor(hasTestTag("group-directory"))
                    rule.onNodeWithTag("group-directory").assertExists()
                }
                val target = "group-room-$archived"
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any {
                    it.entry.room == archived && it.details.archived && it.details.name == "Alpha 测试群"
                } }
                tap("联系人")
                rule.onNodeWithTag("contacts-list").performScrollToNode(hasTestTag("my-groups"))
                rule.onNodeWithTag("my-groups").performClick()
                directory()
                waitFor(hasTestTag(target))
                rule.onNodeWithTag(target).assertTextContains("已归档")
                rule.onNodeWithTag("group-room-$second").assertTextContains("中文群")
                tap("新建群聊")
                waitFor(hasTestTag("group-name"))
                tap("取消")
                tap("加入群聊")
                waitFor(hasTestTag("invite-input"))
                tap("关闭")
                val instrumentation = InstrumentationRegistry.getInstrumentation()
                rule.onNodeWithTag("group-query").performClick().performTextInput("%")
                keyboard(scenario, true)
                instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                keyboard(scenario, false)
                rule.onNodeWithTag("group-query").assertTextContains("%")
                waitFor(hasText("未找到群组"))
                rule.onNodeWithText("可以创建群聊，或通过邀请链接和二维码申请加入。").assertIsDisplayed()
                capture("group-empty")
                val invalid = "群".repeat(134)
                search(invalid)
                val error = hasText("搜索内容过长，请缩短后重试。")
                waitFor(error)
                rule.onNodeWithTag(target).assertDoesNotExist()
                rule.onNodeWithTag("group-room-$second").assertDoesNotExist()
                tap("新建群聊")
                waitFor(hasTestTag("group-name"))
                tap("取消")
                waitFor(error)
                tap("加入群聊")
                waitFor(hasTestTag("invite-input"))
                tap("关闭")
                rotateBothWays(scenario) {
                    directory()
                    rule.onNodeWithTag("group-directory").performScrollToNode(error)
                    rule.onNode(error).assertIsDisplayed()
                    rule.onNodeWithTag("group-query").assertTextContains(invalid)
                }
                waitFor(error)
                rule.onNodeWithTag("group-query").assertTextContains(invalid)
                rule.onNodeWithContentDescription("清除搜索").performClick()
                waitFor(hasTestTag(target))
                waitFor(hasTestTag("group-room-$second"))
                search(" ALPHA ")
                waitFor(hasTestTag(target))
                rule.onNodeWithTag("group-room-$second").assertDoesNotExist()
                scenario.recreate()
                waitFor(hasTestTag(target))
                rule.onNodeWithTag("group-query").assertTextContains(" ALPHA ")
                blockGateway = true
                gateway.get().close()
                rule.waitUntil(15000) { !model.ui.value.online }
                search("测试")
                waitFor(hasTestTag(target))
                rule.onNodeWithTag(target).performClick()
                rule.waitUntil(10000) { model.ui.value.selected == archived }
                waitFor(hasContentDescription("返回"))
                rule.onNodeWithContentDescription("返回").performClick()
                waitFor(hasTestTag(target))
                rule.onNodeWithTag("group-query").assertTextContains("测试")
                blockGateway = false
                rule.waitUntil(25000) { model.ui.value.online }
                waitFor(hasTestTag(target))
                rule.onNodeWithTag(target).performClick()
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithTag("group-members").performScrollToNode(hasText("退出群聊"))
                tap("退出群聊")
                tap("确认")
                rule.waitUntil(30000) { model.ui.value.selected == null && model.ui.value.rooms.none { it.entry.room == archived } }
                waitFor(hasText("未找到群组"))
                rule.onNodeWithTag(target).assertDoesNotExist()
                rule.onNodeWithContentDescription("清除搜索").performClick()
                waitFor(hasTestTag("group-room-$second"))
                rule.onNodeWithTag(target).assertDoesNotExist()
                // The authenticated room list can update before the personal event arrives.
                val local = PersonalSync(context, viewer)
                runBlocking {
                    kotlinx.coroutines.withTimeout(25000) {
                        while (local.conversationDetails()[archived]?.groupRevoked != true) kotlinx.coroutines.delay(150)
                    }
                }
            }
        } finally {
            blockGateway = false
            runBlocking { account.signOut() }
        }
    }
}
