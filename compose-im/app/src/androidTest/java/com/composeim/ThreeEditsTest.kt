package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class ThreeEditsTest : NativeUiFixture() {
    @Test fun preserveDraftAcrossAppleRace() = fixture { context, _, account, _ ->
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("iosDevice") && args.containsKey("macDevice"))
        val nonce = checkNotNull(args.getString("fixture"))
        require(nonce.matches(Regex("[a-f0-9]{16}")))
        val room = UUID.fromString(args.getString("swiftRoom"))
        val message = UUID.fromString(args.getString("swiftMessage"))
        val owner = runBlocking { account.signIn("swift$nonce", "isolated-e2e-password") }
        check(owner.user == UUID.fromString(args.getString("swiftUser")))
        check(setOf(owner.device, UUID.fromString(args.getString("iosDevice")),
            UUID.fromString(args.getString("macDevice"))).size == 3)
        val history = RoomHistory(context, owner)
        val model = NativeModel(context, account)
        fun field() = rule.onNodeWithTag("edit-value")
        fun row() = model.ui.value.messages.singleOrNull { it.id == message }
        fun marker(stage: String) = context.filesDir.resolve("$nonce-$stage")
        fun startDraft(body: String, text: String, stage: String) {
            waitFor(hasText(body))
            rule.onNodeWithText(body).performTouchInput { longClick() }
            tap("编辑")
            waitFor(hasTestTag("edit-value"))
            field().performTextReplacement(text)
            rule.waitUntil(10000) { runBlocking { history.savedEdits(room).singleOrNull()?.text == text } }
            check(marker(stage).createNewFile())
        }
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(30000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            val draft = "保留的旧草稿"
            startDraft("local-gateway-smoke-message", draft, "race")
            val candidates = listOf("iOS-$nonce", "Mac-$nonce")
            rule.waitUntil(90000) { candidates.any { marker(it).exists() } && row()?.revision == 2L }
            val winner = candidates.single { marker(it).exists() }
            check(row()?.text == winner)
            waitFor(hasText("放弃草稿并刷新"))
            field().assertTextContains(draft)
            rule.onNodeWithText("保存").assertDoesNotExist()
            // Also verify that bypassing the UI guard cannot overwrite the winning revision.
            val stale = Mutation(owner.user, room, message, 1, MessageChange.Edit(draft))
            runBlocking {
                val api = account.mutations(owner)
                val rejected = MutationResult.Rejected("revisionConflict")
                check(api.submit(stale) == rejected)
                check(api.recover(stale) == rejected)
            }
            tap("放弃草稿并刷新")
            field().assertTextContains(winner)
            rule.onNodeWithText("保存").assertIsNotEnabled()
            val next = "Android-$nonce"
            field().performTextReplacement("  $next  ")
            tap("保存")
            rule.waitUntil(30000) { model.ui.value.messageEdit == null && row()?.revision == 3L }
            check(row()?.text == next)
            startDraft(next, "撤回后不能恢复", "withdraw")
            rule.waitUntil(90000) { row()?.let { it.revision == 4L && it.withdrawn } == true }
            waitFor(hasText("消息已撤回"))
            rule.onNodeWithTag("edit-value").assertDoesNotExist()
            check(model.ui.value.messageEdit == null && runBlocking { history.savedEdits(room).isEmpty() })
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
