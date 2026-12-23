package com.composeim

import com.composeim.client.Conversation
import com.composeim.client.ConversationStatus
import kotlinx.collections.immutable.PersistentList
import kotlinx.collections.immutable.persistentListOf
import kotlinx.collections.immutable.toPersistentList

/** Derived once per inbox snapshot. Keep the full order for search and authorization checks. */
internal class RoomSections(source: List<Conversation>) {
    val all = source.toPersistentList()
    val visible: PersistentList<Conversation>
    val archived: PersistentList<Conversation>
    val unread: Long

    init {
        val archive = persistentListOf<Conversation>().builder()
        var main: PersistentList.Builder<Conversation>? = null
        var count = 0L
        all.forEachIndexed { index, room ->
            if (room.details.archived) {
                if (main == null) {
                    main = persistentListOf<Conversation>().builder().apply { addAll(all.subList(0, index)) }
                }
                archive.add(room)
            } else {
                main?.add(room)
                count += (room.status as? ConversationStatus.Ready)?.unreadCount ?: 0
            }
        }
        visible = main?.build() ?: all
        archived = archive.build()
        unread = count
    }

    override fun equals(other: Any?) = this === other || other is RoomSections && all == other.all
    override fun hashCode() = all.hashCode()

    companion object {
        val Empty = RoomSections(emptyList())
    }
}
