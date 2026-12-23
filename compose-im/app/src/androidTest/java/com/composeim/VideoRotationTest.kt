package com.composeim

import android.accessibilityservice.AccessibilityService
import android.app.UiAutomation
import android.content.ContentValues
import android.content.res.Configuration
import android.provider.MediaStore
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class VideoRotationTest : NativeUiFixture() {
    @Test fun originalChoiceSurvivesRotationAndBackCancels() = fixture { context, name, account, peer ->
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.uiAutomation
        val resolver = context.contentResolver
        val raw = instrumentation.context.assets.open("video-private.mp4").use { it.readBytes() }
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "发送方")) }
        val other = runBlocking {
            val recipient = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接收方"))
            val contacts = peer.contacts(recipient)
            contacts.change(contacts.prepare(contacts.state(owner.user), ContactAction.REQUEST))
            recipient
        }
        val clip = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "movie-$name.mp4")
            put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }))
        val model = NativeModel(context, account)
        try {
            checkNotNull(resolver.openOutputStream(clip)).use { it.write(raw) }
            withMainActivity(context, model) { scenario ->
                tap("联系人")
                acceptOnlyRequest()
                waitFor(hasContentDescription("发消息"))
                rule.onNodeWithContentDescription("发消息").performClick()
                waitFor(hasTestTag("message"))
                val room = checkNotNull(model.ui.value.selected)
                fun rotate(rotation: Int, orientation: Int, expected: String = "发送原视频") {
                    var old: MainActivity? = null
                    scenario.onActivity { old = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) {
                        old?.isDestroyed == true && context.resources.configuration.orientation == orientation
                    }
                    waitFor(hasText(expected))
                    check(model.ui.value.selected == room)
                }
                val choice = rule.onNodeWithText("发送原视频")
                fun checkChoice() {
                    val layout = mutableListOf<TextLayoutResult>()
                    rule.onNodeWithText("发送原视频", useUnmergedTree = true)
                        .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { check(it(layout)) }
                    val result = layout.single()
                    // Compose may lay out a paragraph at the maximum width and shrink the Text node
                    // to its content. Compare the visible lines with the node, not the paragraph width.
                    check(!result.didOverflowHeight && (0 until result.lineCount).all {
                        !result.isLineEllipsized(it) && result.getLineRight(it) <= result.size.width + 1
                    }) {
                        "Video option clipped at ${context.resources.configuration.orientation} " +
                            "size=${result.size} text=${result.multiParagraph.width}x${result.multiParagraph.height}"
                    }
                    val label = rule.onNodeWithText("发送原视频", useUnmergedTree = true).fetchSemanticsNode()
                    check(label.boundsInRoot.height + 1 >= result.size.height)
                    choice.assertIsDisplayed().assertHeightIsAtLeast(48.dp)
                }
                selectVideo(clip)
                checkChoice()
                choice.assertIsOff().performClick()
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                checkChoice()
                choice.assertIsOn()
                check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                check(model.ui.value.selected == room && model.ui.value.attachment == null &&
                    room !in model.ui.value.activeUploads && model.ui.value.messages.isEmpty())
                selectVideo(clip)
                checkChoice()
                choice.assertIsOff().performClick()
                rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                checkChoice()
                choice.assertIsOn()
                rule.onNode(hasText("发送") and hasAnyAncestor(isDialog())).assertIsDisplayed().performClick()
                rule.waitUntil(45000) { model.ui.value.messages.any { it.media.isNotEmpty() } }
                val sent = model.ui.value.messages.single()
                check(sent.sender == owner.user)
                val bytes = runBlocking { peer.resources(other).download(room, sent.id, sent.media.single()) }
                check(bytes.contentEquals(raw))

                val target = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "复制目标", listOf(other.user))) }
                rule.runOnUiThread { model.refreshDirectory() }
                rule.waitUntil(30000) {
                    model.ui.value.rooms.any { it.entry.room == target && it.status is ConversationStatus.Ready }
                }
                waitFor(hasContentDescription("视频封面"))
                rule.onNodeWithContentDescription("视频封面").performScrollTo().performTouchInput { longClick() }
                waitFor(hasText("复制附件"))
                rule.onNodeWithText("复制附件").performScrollTo().performClick()
                waitFor(hasText("复制附件到"))
                val candidate = rule.onNodeWithTag("copy-target-$target")
                candidate.assertIsDisplayed()
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE, "复制附件到")
                candidate.performScrollTo().assertIsDisplayed().assertHasClickAction().assertHeightIsAtLeast(48.dp)
                rule.onNodeWithTag("copy-target-$room").assertDoesNotExist()
                check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                check(model.ui.value.selected == room && model.ui.value.messages.single().id == sent.id)
                check(model.ui.value.copies.isEmpty())
                runBlocking {
                    check(MessagingClient(context, account, owner).attachmentCopies.pending().isEmpty())
                    val history = RoomHistory(context, other)
                    peer.withRealtime { history.synchronize(it, target) }
                    check(history.messages(target).none { it.media.isNotEmpty() })
                }
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            resolver.delete(clip, null, null)
            runBlocking { account.signOut() }
        }
    }
}
