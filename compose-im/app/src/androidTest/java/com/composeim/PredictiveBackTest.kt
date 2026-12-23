package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import android.os.SystemClock
import android.provider.Settings
import android.view.InputDevice
import android.view.MotionEvent
import androidx.compose.ui.test.*
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.viewModelScope
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

@SdkSuppress(minSdkVersion = 34)
class PredictiveBackTest : GatewayUiFixture() {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    // Inject through Android's input dispatcher so the system owns the edge gesture.
    private fun edge(cancel: Boolean, fromRight: Boolean = false, preview: () -> Unit) {
        val display = instrumentation.targetContext.resources.displayMetrics
        val automation = instrumentation.uiAutomation
        val start = SystemClock.uptimeMillis()
        fun send(action: Int, fraction: Float) {
            val distance = 1f + display.widthPixels * fraction
            val x = if (fromRight) display.widthPixels - distance else distance
            val event = MotionEvent.obtain(start, SystemClock.uptimeMillis(), action,
                x, display.heightPixels * .56f, 0)
            try {
                event.source = InputDevice.SOURCE_TOUCHSCREEN
                check(automation.injectInputEvent(event, true))
            } finally { event.recycle() }
        }
        send(MotionEvent.ACTION_DOWN, 0f)
        try {
            for (step in 1..18) {
                SystemClock.sleep(14)
                send(MotionEvent.ACTION_MOVE, step * .025f)
            }
            preview()
            if (cancel) {
                for (step in 17 downTo 0) {
                    SystemClock.sleep(12)
                    send(MotionEvent.ACTION_MOVE, step * .025f)
                }
            }
        } finally {
            send(MotionEvent.ACTION_UP, if (cancel) 0f else .45f)
        }
    }

    @Before fun requireGestures() {
        assumeTrue("Requires system gesture navigation",
            Settings.Secure.getInt(rule.activity.contentResolver, "navigation_mode", -1) == 2)
    }

    @Test fun searchCancelThenCommitKeepsInboxAnchor() {
        val model = NativeModel(rule.activity.application, null)
        val rooms = List(100) { index ->
            Conversation(DirectoryEntry(UUID(2, index.toLong()), ConversationKind.GROUP, 1, 1),
                ConversationStatus.Ready(0, 0, 0, 0, 0, null), ConversationDetails(name = "读书会 $index"))
        }
        val snapshot = ClientState(starting = false, online = true, roomSections = RoomSections(rooms))
        val anchor = hasTestTag("conversation-${rooms[50].entry.room}")
        val hit = hasTestTag("search-room-${rooms[91].entry.room}")
        val query = rule.onNodeWithTag("query")
        try {
            useAppWindow()
            rule.setContent { NativeTheme { Workspace(snapshot, model) } }
            rule.onNodeWithTag("conversation-list").performScrollToIndex(50)
            val initial = rule.onNode(anchor).fetchSemanticsNode().boundsInRoot.top
            rule.onNodeWithContentDescription("搜索").performClick()
            waitFor(hasTestTag("query"))
            query.performTextInput("读书会 91")
            query.performImeAction()
            waitFor(hit)
            rule.waitUntil(5000) {
                rule.runOnUiThread {
                    ViewCompat.getRootWindowInsets(rule.activity.window.decorView)
                        ?.isVisible(WindowInsetsCompat.Type.ime()) == false
                }
            }
            fun preview() {
                rule.waitUntil(4000) {
                    rule.onAllNodes(anchor, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                }
                rule.onNode(anchor, useUnmergedTree = true).assertIsDisplayed()
                query.assertTextContains("读书会 91")
            }
            rule.onNode(anchor).assertDoesNotExist()
            edge(cancel = true, preview = ::preview)
            rule.waitForIdle()
            query.assertTextContains("读书会 91")
            rule.onNode(hit).assertIsDisplayed()
            rule.onNode(anchor).assertDoesNotExist()
            edge(cancel = false, fromRight = true, preview = ::preview)
            waitFor(anchor)
            query.assertDoesNotExist()
            rule.onNode(hit).assertDoesNotExist()
            check(rule.onNode(anchor).fetchSemanticsNode().boundsInRoot.top == initial)
        } finally { model.viewModelScope.cancel() }
    }

    @Test fun fileSearchAndOriginReturnThroughLibrary() = fixture { context, name, account, _ ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "文件测试")) }
        val group = runBlocking { account.groups(viewer).create(GroupCreation(viewer.user, "项目资料", emptyList())) }
        val automation = instrumentation.uiAutomation
        val subject = "周报原消息"
        val filename = "周报-5.txt"
        val query = "周报"
        val field = rule.onNode(hasSetTextAction() and hasText("搜索文件名"))
        val library = hasText("传输任务")
        val profile = hasText("账号安全")
        val result = hasText(filename) and hasAnyAncestor(hasTestTag("file-list"))
        runBlocking {
            val uploader = account.resources(viewer)
            val outbox = MessageOutbox(context, viewer)
            val names = (1..11).map { "周报-$it.txt" } + "清单.txt"
            val batches = names.chunked(7).mapIndexed { index, batch ->
                val ids = batch.map {
                    uploader.upload(AttachmentUpload(group, it, "text/plain"), it.encodeToByteArray())
                }
                val text = if (filename in batch) subject else "其他资料 $index"
                outbox.enqueue(group, text, ids)
            }
            account.withRealtime { session ->
                batches.forEach { check(outbox.deliver(session, it) is Delivery.Sent) }
                RoomHistory(context, viewer).synchronize(session, group)
            }
        }
        val model = NativeModel(context, account)
        try {
            withMainActivity(context, model) { scenario ->
                fun ime(visible: Boolean) {
                    rule.waitUntil(8000) {
                        var matches = false
                        scenario.onActivity {
                            matches = ViewCompat.getRootWindowInsets(it.window.decorView)
                                ?.isVisible(WindowInsetsCompat.Type.ime()) == visible
                        }
                        matches
                    }
                }
                fun rotate(rotation: Int, orientation: Int) {
                    var old: MainActivity? = null
                    scenario.onActivity { old = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) {
                        old?.isDestroyed == true && context.resources.configuration.orientation == orientation
                    }
                }
                fun filtered() {
                    waitFor(result)
                    field.assertTextContains(query)
                    rule.onNodeWithText("文件").assertIsSelected()
                    rule.onNodeWithText("清单.txt").assertDoesNotExist()
                    rule.onNode(result).assertIsDisplayed()
                }
                fun preview(previous: SemanticsMatcher) {
                    rule.waitUntil(6000) { rule.onNode(previous, useUnmergedTree = true).isDisplayed() }
                }
                waitFor(hasTestTag("conversation-$group"))
                tap("我的")
                tap("文件与存储")
                tap("浏览文件")
                waitFor(hasText("清单.txt"))
                rule.onNodeWithText("文件").performScrollTo().performClick()
                field.performClick().performTextInput(query)
                field.assertTextContains(query)
                ime(true)
                field.assertTextContains(query)
                waitFor(hasText("周报-8.txt"))
                rule.onNodeWithText("清单.txt").assertDoesNotExist()
                edge(cancel = false) { rule.onNode(library).assertDoesNotExist() }
                ime(false)
                waitFor(hasText("周报-8.txt"))
                rule.onNodeWithTag("file-list").performScrollToNode(result)
                filtered()
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                waitFor(hasTestTag("file-list"))
                val list = rule.onNodeWithTag("file-list")
                list.performScrollToIndex(7)
                filtered()
                automation.waitForIdle(1000, 6000)
                capture("file-search-landscape")
                val viewport = list.fetchSemanticsNode().boundsInRoot
                val search = field.fetchSemanticsNode().boundsInRoot
                val retained = rule.onNodeWithText("仅本机保留").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
                check(search.right <= retained.left && retained.bottom <= viewport.top)
                for (label in listOf("周报-4.txt", filename)) {
                    val row = rule.onNodeWithText(label).assertIsDisplayed().fetchSemanticsNode()
                    check(row.boundsInRoot.height == row.size.height.toFloat())
                }
                rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                filtered()
                rule.onNodeWithText("周报-8.txt").assertIsNotDisplayed()
                val top = rule.onNode(result).fetchSemanticsNode().boundsInRoot.top
                rule.onNode(result).performClick()
                tap("查看原消息")
                waitFor(hasText(subject))
                check(model.ui.value.selected == group)
                edge(cancel = true) { preview(result) }
                waitFor(hasText(subject))
                rule.onNode(result).assertDoesNotExist()
                check(model.ui.value.selected == group)
                edge(cancel = false, fromRight = true) { preview(result) }
                filtered()
                check(model.ui.value.selected == null)
                check(rule.onNode(result).fetchSemanticsNode().boundsInRoot.top == top)
                edge(cancel = true) { preview(library) }
                filtered()
                rule.onNode(library).assertDoesNotExist()
                edge(cancel = false, fromRight = true) { preview(library) }
                waitFor(library)
                field.assertDoesNotExist()
                edge(cancel = true) { preview(profile) }
                rule.onNode(library).assertIsDisplayed()
                rule.onNode(profile).assertDoesNotExist()
                edge(cancel = false, fromRight = true) { preview(profile) }
                waitFor(profile)
                rule.onNode(library).assertDoesNotExist()
                rule.onNode(hasText("我的") and isSelected()).assertExists()
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun incomingMessageDuringChatPreviewDoesNotDiscardDraft() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "返回成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "返回群主")) }
        val group = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "返回测试", listOf(viewer.user))) }
        val model = NativeModel(context, account)
        val row = hasTestTag("conversation-$group")
        val editor = rule.onNodeWithTag("message")
        val draft = "周四确认"
        val incoming = "请确认周四的时间"
        try {
            withMainActivity(context, model) { scenario ->
                fun keyboard(visible: Boolean) {
                    rule.waitUntil(8000) {
                        var matches = false
                        scenario.onActivity {
                            matches = ViewCompat.getRootWindowInsets(it.window.decorView)
                                ?.isVisible(WindowInsetsCompat.Type.ime()) == visible
                        }
                        matches
                    }
                }
                fun preview() {
                    rule.waitUntil(4000) {
                        rule.onAllNodes(row, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
                    }
                    rule.onNode(row, useUnmergedTree = true).assertIsDisplayed()
                    check(model.ui.value.selected == group)
                    editor.assertTextContains(draft)
                }
                waitFor(row)
                rule.onNode(row).performClick()
                waitFor(hasTestTag("message"))
                editor.performClick().performTextInput(draft)
                keyboard(true)
                edge(cancel = false) { rule.onNode(row).assertDoesNotExist() }
                keyboard(false)
                editor.assertTextContains(draft)
                rule.onNode(row).assertDoesNotExist()
                edge(cancel = true) {
                    preview()
                    runBlocking {
                        val outbox = MessageOutbox(context, owner)
                        peer.withRealtime { check(outbox.deliver(it, outbox.enqueue(group, incoming)) is Delivery.Sent) }
                    }
                    rule.waitUntil(10000) { model.ui.value.messages.any { it.text == incoming } }
                    preview()
                }
                waitFor(hasText(incoming))
                rule.onNode(row).assertDoesNotExist()
                editor.assertTextContains(draft)
                check(model.ui.value.selected == group)
                edge(cancel = false, fromRight = true, preview = ::preview)
                waitFor(row)
                rule.waitUntil(5000) { model.ui.value.selected == null }
                editor.assertDoesNotExist()
                rule.onNode(row).assertTextContains("[草稿]").performClick()
                waitFor(hasTestTag("message"))
                editor.assertTextContains(draft)
                waitFor(hasText(incoming))
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun secondaryPagesPreviewCancelCommitAndRotate() = fixture { context, name, account, _ ->
        runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "页面返回")) }
        val model = NativeModel(context, account)
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val contactsHome = hasText("通过邀请加入群聊")
        val profileHome = hasText("账号安全")
        val libraryHome = hasText("下载与网络")
        try {
            withMainActivity(context, model) {
                fun rotate(rotation: Int, orientation: Int) {
                    automation.setRotation(rotation)
                    rule.waitUntil(8000) { context.resources.configuration.orientation == orientation }
                    rule.waitForIdle()
                    automation.waitForIdle(1000, 6000)
                }
                fun preview(previous: SemanticsMatcher) {
                    rule.waitUntil(6000) { rule.onNode(previous, useUnmergedTree = true).isDisplayed() }
                }
                fun verifyPage(
                    entry: SemanticsMatcher,
                    marker: SemanticsMatcher,
                    previous: SemanticsMatcher,
                    verifyRotation: Boolean = false
                ) {
                    waitFor(entry)
                    rule.onNode(entry).performClick()
                    waitFor(marker)
                    if (verifyRotation) {
                        rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                        waitFor(marker)
                        rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                        waitFor(marker)
                    }
                    edge(cancel = true) { preview(previous) }
                    waitFor(marker)
                    rule.onNode(previous).assertDoesNotExist()
                    edge(cancel = false, fromRight = true) { preview(previous) }
                    waitFor(previous)
                    rule.onNode(marker).assertDoesNotExist()
                }
                tap("联系人")
                waitFor(contactsHome)
                verifyPage(
                    entry = hasTestTag("friend-requests"),
                    marker = hasContentDescription("添加好友"),
                    previous = contactsHome,
                    verifyRotation = true
                )
                verifyPage(
                    entry = hasTestTag("my-groups"),
                    marker = hasText("我的群组") and !hasTestTag("my-groups"),
                    previous = contactsHome
                )
                tap("我的")
                waitFor(profileHome)
                verifyPage(
                    entry = hasText("隐私设置"),
                    marker = hasText("隐私设置") and !hasClickAction(),
                    previous = profileHome,
                    verifyRotation = true
                )
                verifyPage(
                    entry = hasText("登录设备"),
                    marker = hasText("刷新设备列表"),
                    previous = profileHome,
                    verifyRotation = true
                )
                verifyPage(
                    entry = hasText("收藏"),
                    marker = hasText("收藏") and !hasClickAction(),
                    previous = profileHome
                )
                verifyPage(
                    entry = hasText("表情包"),
                    marker = hasText("表情包") and !hasClickAction(),
                    previous = profileHome
                )
                tap("文件与存储")
                waitFor(libraryHome)
                verifyPage(
                    entry = libraryHome,
                    marker = hasText("下载与网络") and !hasClickAction(),
                    previous = hasText("浏览文件"),
                    verifyRotation = true
                )
                edge(cancel = true) { preview(profileHome) }
                waitFor(hasText("浏览文件"))
                rule.onNode(profileHome).assertDoesNotExist()
                edge(cancel = false, fromRight = true) { preview(profileHome) }
                waitFor(profileHome)
                rule.onNode(hasText("浏览文件")).assertDoesNotExist()
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
