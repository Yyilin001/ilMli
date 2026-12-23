package com.composeim

import android.graphics.Bitmap
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import java.util.UUID

internal data class MessageAuthor(val name: String, val profile: Profile?, val photo: Bitmap?)

/** One avatar producer per visible author, scoped to this room and the current presentation lease. */
@Composable
internal fun messageAuthors(
    state: ClientState, model: NativeModel, direct: ProfileResult?, members: Map<UUID, ProfileResult.Visible>,
): Map<UUID, MessageAuthor> {
    val viewer = state.id ?: return emptyMap()
    val authors = mutableMapOf<UUID, MessageAuthor>()
    val own = state.profile?.takeIf { it.user == viewer.user }
    val ownImage = if (own?.avatar != null) ownPhoto(state, model) else null
    authors[viewer.user] = MessageAuthor(own?.displayName ?: "我", own, ownImage)
    val visible = (direct as? ProfileResult.Visible)?.let { display ->
        display.profile?.let { mapOf(it.user to display) }
    } ?: members
    for ((user, display) in visible) key(user) {
        val profile = display.profile
        if (profile != null && profile.user == user) {
            authors[user] = MessageAuthor(display.name ?: user.toString().take(8), profile, profileAvatar(display, model))
        }
    }
    return authors
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun MessageAuthorRow(
    message: UUID, mine: Boolean, author: MessageAuthor?, bubble: @Composable (() -> Unit) -> Unit,
) {
    var showing by remember(message) { mutableStateOf(false) }
    val label = if (mine) "查看我的资料" else "查看发送者资料"
    val enabled = author?.profile != null
    val portrait: @Composable () -> Unit = {
        Box(Modifier.size(48.dp).testTag("message-avatar-$message")
            .semantics { contentDescription = label }
            .clickable(enabled = enabled, role = Role.Button) { showing = true }, contentAlignment = Alignment.Center) {
            Avatar(author?.name ?: "?", author?.photo, 40.dp)
        }
    }
    Row(Modifier.fillMaxWidth().semantics { isTraversalGroup = true }, horizontalArrangement = Arrangement.spacedBy(6.dp,
        if (mine) Alignment.End else Alignment.Start), verticalAlignment = Alignment.Top) {
        if (!mine) portrait()
        Box(Modifier.weight(1f, fill = false)) { bubble { if (enabled) showing = true } }
        if (mine) portrait()
    }
    if (showing) ModalBottomSheet(onDismissRequest = { showing = false }) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 16.dp).testTag("message-profile"),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (author?.profile == null) Text("暂时无法查看资料") else {
                Avatar(author.name, author.photo, 80.dp)
                Text(author.name, style = MaterialTheme.typography.titleLarge)
                author.profile.displayName?.takeIf { it != author.name }?.let { Text(it) }
                author.profile.handle?.let { Text("@$it", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            TextButton({ showing = false }) { Text("关闭") }
        }
    }
}
