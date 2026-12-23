package com.composeim

import android.os.Bundle
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import com.composeim.client.FileCursor
import com.composeim.client.FileQuery
import com.composeim.client.Identity

// At most 24 KiB of page boundaries and scroll offsets in the activity's saved state.
private const val SAVED_PAGES = 512

internal class FilePager {
    private class Position(val cursor: FileCursor?, val index: Int, val offset: Int)
    private val previous = ArrayDeque<Position>()
    var after by mutableStateOf<FileCursor?>(null)
        private set
    var scroll by mutableStateOf(LazyListState())
        private set

    val jumpToStart: Boolean get() = after != null && previous.isEmpty()

    private fun position() = Position(after, scroll.firstVisibleItemIndex, scroll.firstVisibleItemScrollOffset)

    private fun show(position: Position) {
        after = position.cursor
        scroll = LazyListState(position.index, position.offset)
    }

    fun next(cursor: FileCursor) {
        previous.addLast(position())
        show(Position(cursor, 0, 0))
    }

    fun back() = show(previous.removeLastOrNull() ?: Position(null, 0, 0))

    fun reset() {
        previous.clear()
        show(Position(null, 0, 0))
    }

    private fun save(): Bundle {
        val pages = previous.takeLast(SAVED_PAGES - 1) + position()
        val cursors = pages.mapNotNull { it.cursor }
        return Bundle().apply {
            if (cursors.isNotEmpty()) putBundle("path", FileCursor.savePath(cursors))
            putIntArray("scroll", IntArray(pages.size * 2) { i ->
                if (i % 2 == 0) pages[i / 2].index else pages[i / 2].offset
            })
        }
    }

    companion object {
        fun saver(owner: Identity, query: FileQuery) = Saver<FilePager, Bundle>(
            save = { it.save() },
            restore = { state ->
                val values = state.getIntArray("scroll") ?: return@Saver null
                if (values.size !in 2..SAVED_PAGES * 2 || values.size % 2 != 0 || values.any { it < 0 }) return@Saver null
                val path = state.getBundle("path")?.let {
                    FileCursor.restorePath(it, owner, query) ?: return@Saver null
                }.orEmpty()
                val count = values.size / 2
                val first = count - path.size
                if (first !in 0..1) return@Saver null
                FilePager().apply {
                    repeat(count) { i ->
                        val page = Position(path.getOrNull(i - first), values[i * 2], values[i * 2 + 1])
                        if (i == count - 1) show(page) else previous.addLast(page)
                    }
                }
            }
        )
    }
}

@Composable
internal fun rememberFilePager(owner: Identity, query: FileQuery): FilePager =
    rememberSaveable(owner, query, saver = FilePager.saver(owner, query)) { FilePager() }
