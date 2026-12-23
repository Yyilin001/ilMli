package com.composeim

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.composeim.client.*
import java.util.UUID
import kotlinx.collections.immutable.mutate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first

/** Only in the isolated benchmark APK. No account or network is required. */
class BenchmarkActivity : ComponentActivity() {
    private val model by viewModels<NativeModel> {
        viewModelFactory { initializer { NativeModel(application, null) } }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        val burst = intent.getBooleanExtra("burst", false)
        setContent {
            val scroll = rememberLazyListState()
            var sections by remember { mutableStateOf(RoomSections.Empty) }
            var overlaps by remember { mutableIntStateOf(0) }
            LaunchedEffect(scroll) {
                sections = withContext(Dispatchers.Default) { RoomSections(List(10_000) { row(it, 1) }) }
                if (!burst) return@LaunchedEffect
                snapshotFlow { scroll.isScrollInProgress }.first { it }
                var sequence = 1L
                while (true) {
                    val start = scroll.firstVisibleItemIndex
                    sequence++
                    val previous = sections.all
                    sections = withContext(Dispatchers.Default) {
                        RoomSections(previous.mutate { rows ->
                            for (i in start until minOf(start + 50, rows.size)) rows[i] = row(i, sequence)
                        })
                    }
                    if (scroll.isScrollInProgress) overlaps++
                    delay(100)
                }
            }
            if (sections.all.isEmpty()) return@setContent
            val progressed by remember {
                derivedStateOf { scroll.firstVisibleItemIndex >= 10 && (!burst || overlaps >= 5) }
            }
            MaterialTheme {
                Box(Modifier.semantics { contentDescription = if (progressed) "scrolled" else "ready" }) {
                    Rooms(ClientState(starting = false, online = true, roomSections = sections), scroll, false, model) {}
                }
            }
        }
    }
}

private fun row(index: Int, sequence: Long): Conversation {
    val preview = ConversationPreview(UUID(index.toLong(), sequence), UUID(1, 1), sequence, 1,
        "今天的会议记录 · $sequence", 0, 1735689600000L + index)
    return Conversation(DirectoryEntry(UUID(2, index.toLong()), ConversationKind.DIRECT, 1, 1),
        ConversationStatus.Ready(sequence, 0, 0, 0, 1, preview), ConversationDetails(name = "项目 $index"))
}
