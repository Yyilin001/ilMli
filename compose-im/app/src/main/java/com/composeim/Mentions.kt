package com.composeim

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.composeim.client.MentionTarget
import java.util.UUID

internal class InvalidMention(val feedback: String) : Exception(feedback)

internal suspend fun resolveMentions(input: String, lookup: suspend (String) -> UUID?): List<MentionTarget> {
    val handles = input.split(',', '，', '\n').map { it.trim() }.filter { it.isNotEmpty() }
    if (handles.size > MentionTarget.LIMIT) throw InvalidMention("每条消息最多提及 ${MentionTarget.LIMIT} 个目标")
    val targets = linkedSetOf<MentionTarget>()
    for (handle in handles) {
        val target = if (handle.equals("@all", ignoreCase = true)) MentionTarget.Everyone
        else {
            val id = try { lookup(handle) }
            catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
            catch (_: Exception) { null }
            MentionTarget.User(id ?: throw InvalidMention("无法解析提及对象，请检查公开 ID 后重试"))
        }
        if (!targets.add(target)) throw InvalidMention("提及对象不能重复")
    }
    return targets.toList()
}

@Composable
internal fun MentionSummary(targets: List<MentionTarget>) {
    if (targets.isEmpty()) return
    val count = targets.count { it is MentionTarget.User }
    val summary = when {
        count == 0 -> "提及所有人"
        MentionTarget.Everyone in targets -> "提及所有人及 $count 位成员"
        else -> "提及 $count 位成员"
    }
    Text(summary, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
}
