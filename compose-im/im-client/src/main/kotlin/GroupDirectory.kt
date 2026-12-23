package com.composeim.client

import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

/** SQLite NOCASE folds ASCII only. Match literal characters, including percent and underscore. */
private fun String.directoryKey() = buildString(length) {
    for (char in this@directoryKey) append(if (char in 'A'..'Z') char.lowercaseChar() else char)
}

data class GroupDirectoryItem(val room: UUID, val title: String, val archived: Boolean)
fun Conversation.groupDirectoryItem(): GroupDirectoryItem? {
    if (entry.kind != ConversationKind.GROUP || status !is ConversationStatus.Ready ||
        details.groupRevoked || entry.membership < details.viewerMembershipRevision) return null
    val title = details.name?.takeIf { it.isNotBlank() } ?: return null
    return GroupDirectoryItem(entry.room, title, details.archived)
}

data class GroupDirectoryPage(val items: List<GroupDirectoryItem>, val next: Int?)

/** Cursors belong to one immutable snapshot. Rebuild it when the authenticated directory changes. */
class GroupDirectory private constructor(private val entries: List<GroupDirectoryItem>) {
    fun page(offset: Int = 0, limit: Int = 50): GroupDirectoryPage {
        require(offset in 0..entries.size && limit in 1..100)
        val end = offset + minOf(limit, entries.size - offset)
        return GroupDirectoryPage(entries.subList(offset, end), end.takeIf { it < entries.size })
    }

    companion object {
        suspend fun matching(rooms: List<Conversation>, query: String = "") = withContext(Dispatchers.Default) {
            val needle = query.trim().directoryKey()
            require(needle.encodeToByteArray().size <= 400)
            val matches = mutableListOf<Pair<GroupDirectoryItem, ByteArray>>()
            for (room in rooms) {
                ensureActive()
                val item = room.groupDirectoryItem() ?: continue
                val key = item.title.directoryKey()
                if (key.contains(needle)) matches.add(item to key.encodeToByteArray())
            }
            matches.sortWith { (a, left), (b, right) ->
                for (i in 0 until minOf(left.size, right.size)) {
                    val difference = (left[i].toInt() and 255) - (right[i].toInt() and 255)
                    if (difference != 0) return@sortWith difference
                }
                if (left.size != right.size) left.size - right.size else a.room.toString().compareTo(b.room.toString())
            }
            GroupDirectory(java.util.Collections.unmodifiableList(matches.map { it.first }))
        }
    }
}
