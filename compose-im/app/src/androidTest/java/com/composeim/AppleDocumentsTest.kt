package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.security.MessageDigest
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class AppleDocumentsTest : NativeUiFixture() {
    @Test fun restoreBothAppleDocumentsAndObserveWithdrawals() = fixture { context, _, account, _ ->
        val args = InstrumentationRegistry.getArguments()
        val owner = args.getString("documentOwner")?.let(UUID::fromString)
        assumeTrue(owner != null || args.containsKey("iosDigest"))
        val nonce = checkNotNull(args.getString("fixture"))
        val ios = UUID.fromString(args.getString("swiftUser"))
        val mac = UUID.fromString(args.getString("macUser"))
        val model = NativeModel(context, account)
        try {
            useAppWindow()
            rule.setContent { NativeApp(model) }
            enter("account", "android$nonce")
            enter("password", "isolated-e2e-password")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(30000) { model.ui.value.id != null }
            val viewer = checkNotNull(model.ui.value.id)
            val room = if (owner != null) {
                check(viewer.user == owner && setOf(owner, ios, mac).size == 3)
                val created = runBlocking {
                    account.groups(viewer).create(GroupCreation(owner, "三端文档$nonce", listOf(ios, mac)))
                }
                rule.runOnUiThread { model.refreshDirectory() }
                created
            } else {
                check(viewer.user == mac && viewer.device != UUID.fromString(args.getString("macDevice")))
                UUID.fromString(args.getString("swiftRoom"))
            }
            rule.waitUntil(30000) {
                model.ui.value.rooms.any { it.entry.room == room && it.status is ConversationStatus.Ready }
            }
            tap(model.ui.value.rooms.single { it.entry.room == room }.title())
            waitFor(hasTestTag("message"))
            fun barrier(phase: String) {
                val marker = context.filesDir.resolve("$nonce-$phase")
                rule.waitUntil(90000) { marker.exists() }
                check(marker.delete())
            }
            fun awaitUnfreeze() {
                barrier("unfrozen")
                try {
                    waitFor(hasTestTag("message") and isEnabled())
                } catch (timeout: ComposeTimeoutException) {
                    val ui = model.ui.value
                    val details = ui.rooms.singleOrNull { it.entry.room == room }?.details
                    val through = runBlocking { RoomHistory(context, viewer).coverage(room).through }
                    throw AssertionError("Unfreeze timed out, online=${ui.online}, selected=${ui.selected == room}, " +
                        "frozen=${details?.roomFrozen}, allowed=${details?.allowsSending}, " +
                        "groupRestricted=${ui.sendingRestrictedInGroup == room}, through=$through, " +
                        "messages=${ui.messages.map { it.sequence }}", timeout)
                }
            }
            if (owner != null) {
                rule.onNodeWithTag("message").performTextInput("Android ready $nonce")
                rule.onNodeWithContentDescription("发送").performClick()
                val admin = account.groupAdmin(viewer)
                fun change(before: Set<GroupPermission>, after: Set<GroupPermission>): GroupPolicy {
                    rule.onNodeWithContentDescription("群成员").performClick()
                    waitFor(hasTestTag("group-members"))
                    val initial = checkNotNull(model.ui.value.policy)
                    check(initial.permissions.getValue(MemberRole.MEMBER) == before)
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText("成员权限"))
                    tap("成员权限")
                    waitFor(hasTestTag("role-permissions"))
                    for (title in listOf("发送消息", "移除成员", "置顶消息", "禁言成员")) {
                        val row = hasText(title) and isToggleable()
                        rule.onNodeWithTag("role-permissions").performScrollToNode(row)
                        rule.onNode(row).performClick()
                    }
                    tap("保存")
                    waitFor(hasText("更新成员权限"))
                    tap("确认")
                    rule.waitUntil(30000) {
                        val current = model.ui.value
                        current.pendingGroup == null && current.policy?.revision == initial.revision + 1
                    }
                    val result = checkNotNull(model.ui.value.policy)
                    check(result.membership == initial.membership)
                    check(result.permissions == initial.permissions + (MemberRole.MEMBER to after))
                    tap("关闭")
                    rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                    return result
                }
                barrier("draft")
                val grants = setOf(GroupPermission.SEND_MESSAGES)
                val restricted = setOf(GroupPermission.REMOVE_MEMBERS, GroupPermission.PIN_MESSAGES, GroupPermission.MUTE_MEMBERS)
                val denied = change(grants, restricted)
                waitFor(hasText("Android ready $nonce"))
                rule.onNodeWithText("Android ready $nonce").performTouchInput { longClick() }
                tap("编辑")
                waitFor(hasTestTag("edit-value"))
                val unsaved = "保留编辑 $nonce"
                rule.onNodeWithTag("edit-value").performTextReplacement(unsaved)
                check(context.filesDir.resolve("$nonce-freeze").createNewFile())
                rule.waitUntil(60000) { model.ui.value.rooms.singleOrNull { it.entry.room == room }?.details?.roomFrozen == true }
                rule.onNodeWithText("保存").assertIsNotEnabled()
                rule.onNodeWithTag("edit-value").assertTextContains(unsaved)
                tap("取消")
                waitFor(hasText("会话已冻结，暂时无法发送或编辑消息"))
                rule.onNodeWithTag("message").assertIsNotEnabled()
                rule.onNodeWithText("Android ready $nonce").performTouchInput { longClick() }
                waitFor(hasText("撤回"))
                rule.onNodeWithText("编辑").assertDoesNotExist()
                rule.onNodeWithText("回复").assertDoesNotExist()
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                check(context.filesDir.resolve("$nonce-unfreeze").createNewFile())
                awaitUnfreeze()
                rule.onNodeWithTag("message").assertIsEnabled()
                val restored = change(restricted, grants)
                check(restored.revision == denied.revision + 1)
                android.util.Log.i("IMAppleFixture", "$nonce policy $room ${denied.revision} ${restored.revision}")
                barrier("restored")
                fun mute(member: UUID) = runBlocking {
                    val edit = GroupEdit.Moderate(member, denied.membership, System.currentTimeMillis() + 15000)
                    check(admin.apply(GroupCommand(room, edit)) is GroupResult.Saved)
                }
                mute(ios)
                rule.onNodeWithTag("message").performTextInput("iOS muted $nonce")
                rule.onNodeWithContentDescription("发送").performClick()
                barrier("targeted")
                mute(mac)
                rule.onNodeWithTag("message").assertIsEnabled()
                check(model.ui.value.board.memberMuteUntilMillis == 0L)
            }
            rule.waitUntil(90000) {
                val rows = model.ui.value.messages
                rows.count { it.media.isNotEmpty() } == 2 && (owner == null ||
                    (rows.any { it.sender == ios && it.text.startsWith("iOS rendered ") } &&
                        rows.any { it.sender == mac && it.text.startsWith("Mac rendered ") }))
            }
            val docs = model.ui.value.messages.filter { it.media.isNotEmpty() }.sortedBy { it.sequence }
            check(docs.map { it.sender } == listOf(ios, mac) && docs.map { it.text } == listOf("iOS PDF", "Mac PDF"))
            check(docs.map { it.media.single() }.distinct().size == 2)
            val resources = account.resources(viewer)
            val hashes = runBlocking {
                docs.mapIndexed { index, row ->
                    val media = row.media.single()
                    check(row.attachments.getValue(media).type == "application/pdf")
                    val bytes = resources.download(room, row.id, media)
                    val hash = MessageDigest.getInstance("SHA-256").digest(bytes)
                    val digest = hash.joinToString("") { "%02x".format(it) }
                    if (owner == null) {
                        check(digest == args.getString(if (index == 0) "iosDigest" else "macDigest"))
                    } else {
                        val platform = if (index == 0) "iOS" else "Mac"
                        val expected = java.util.Base64.getEncoder().encodeToString(hash)
                        check(model.ui.value.messages.single {
                            it.sender == row.sender && it.text == "$platform rendered $expected"
                        }.sequence > docs.last().sequence)
                    }
                    digest
                }
            }
            if (owner != null) android.util.Log.i("IMAppleFixture", "$nonce group $room ${hashes.joinToString(" ")}")
            val ack = "Android verified $nonce"
            rule.onNodeWithTag("message").performTextInput(ack)
            if (owner == null) {
                check(context.filesDir.resolve("$nonce-freeze").createNewFile())
                waitFor(hasText("会话已冻结，暂时无法发送或编辑消息"))
                rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(ack)
                for (label in listOf("发送", "发送附件", "表情包", "录制语音")) {
                    rule.onNodeWithContentDescription(label).assertIsNotEnabled()
                }
                check(model.ui.value.messages.none { it.text == ack })
                check(context.filesDir.resolve("$nonce-unfreeze").createNewFile())
                awaitUnfreeze()
                rule.waitUntil(60000) {
                    val rows = model.ui.value.messages
                    rows.any { it.text == "iOS resumed $nonce" && it.sender == ios } &&
                        rows.any { it.text == "Mac resumed $nonce" && it.sender == mac }
                }
                rule.onNodeWithTag("message").assertTextContains(ack)
                rule.onNodeWithContentDescription("发送").assertIsEnabled()
            }
            rule.onNodeWithContentDescription("发送").performClick()
            rule.waitUntil(60000) {
                val rows = model.ui.value.messages
                rows.any { it.text == ack } && docs.all { original ->
                    rows.any { it.id == original.id && it.withdrawn && it.media.isEmpty() && it.attachments.isEmpty() }
                }
            }
            val confirmed = model.ui.value.messages.single { it.text == ack }
            check(confirmed.sender == viewer.user && confirmed.sequence > docs.last().sequence)
            if (owner == null) {
                val rows = model.ui.value.messages
                check(confirmed.sequence == 8L)
                check(setOf(rows.single { it.text == "iOS resumed $nonce" }.sequence,
                    rows.single { it.text == "Mac resumed $nonce" }.sequence) == setOf(6L, 7L))
            }
            waitFor(hasText("消息已撤回"))
            rule.onNodeWithText("查看 PDF").assertDoesNotExist()
            runBlocking {
                for (row in docs) {
                    val denied = runCatching { resources.download(room, row.id, row.media.single()) }.exceptionOrNull()
                    check(denied is AccountFailure && denied.status in setOf(403, 404, 410)) {
                        "Expected withdrawn download denial, got ${denied?.javaClass?.simpleName} ${(denied as? AccountFailure)?.status}"
                    }
                }
            }
            android.util.Log.i("IMAppleFixture", "$nonce paired ${docs.first().id} ${docs.last().id} ${confirmed.id}")
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
