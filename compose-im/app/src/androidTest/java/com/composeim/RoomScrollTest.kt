package com.composeim

import android.os.Debug
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import android.view.FrameMetrics
import android.view.Window
import androidx.activity.ComponentActivity
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.collections.immutable.toPersistentList
import kotlinx.collections.immutable.mutate
import kotlinx.coroutines.cancel
import org.junit.Rule
import org.junit.Test

/** Synthetic room snapshots, production list UI. Report timings without hard-coding a device budget. */
class RoomScrollTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun scrollWhileReceiving() {
        val model = NativeModel(rule.activity.application, null)
        val peer = UUID(1, 1)
        fun row(index: Int, sequence: Long): Conversation {
            val room = UUID(2, index.toLong())
            val preview = ConversationPreview(UUID(index.toLong(), sequence), peer, sequence, 1,
                "今天的会议记录 · $sequence", 0, 1735689600000L + index)
            return Conversation(DirectoryEntry(room, ConversationKind.DIRECT, 1, 1),
                ConversationStatus.Ready(sequence, 0, 0, 0, 1, preview), ConversationDetails(name = "项目 $index"))
        }
        var rooms = List(10000) { row(it, 1) }.toPersistentList()
        val state = mutableStateOf(ClientState(starting = false, online = true, roomSections = RoomSections(rooms)))
        lateinit var scroll: LazyListState
        rule.setContent {
            scroll = rememberLazyListState()
            Rooms(state.value, scroll, false, model) {}
        }
        val list = rule.onNode(hasScrollAction())
        list.performTouchInput { swipeUp(durationMillis = 450) }
        rule.waitForIdle()
        val window = rule.activity.window
        val handler = HandlerThread("FrameSample").apply { start() }
        val frames = ConcurrentLinkedQueue<Long>()
        val droppedReports = AtomicInteger()
        val listener = Window.OnFrameMetricsAvailableListener { _, metrics, dropped ->
            droppedReports.addAndGet(dropped)
            val duration = metrics.getMetric(FrameMetrics.TOTAL_DURATION)
            if (duration > 0) frames.add(duration)
        }
        val startIndex = rule.runOnIdle { scroll.firstVisibleItemIndex }
        val start = SystemClock.elapsedRealtime()
        var maxPss = Debug.getPss()
        try {
            rule.runOnUiThread { window.addOnFrameMetricsAvailableListener(listener, Handler(handler.looper)) }
            repeat(8) { batch ->
                rule.runOnIdle {
                    val first = scroll.firstVisibleItemIndex
                    rooms = rooms.mutate { buffer ->
                        repeat(50) { offset -> buffer[first + offset] = row(first + offset, batch + 2L) }
                    }
                    state.value = state.value.copy(roomSections = RoomSections(rooms))
                }
                list.performTouchInput { swipeUp(durationMillis = 450) }
                rule.waitForIdle()
                maxPss = maxOf(maxPss, Debug.getPss())
            }
        } finally {
            rule.runOnUiThread { window.removeOnFrameMetricsAvailableListener(listener) }
            handler.quitSafely()
            handler.join(3000)
            model.viewModelScope.cancel()
        }
        val values = frames.sorted()
        val endIndex = rule.runOnIdle { scroll.firstVisibleItemIndex }
        check(endIndex > startIndex && values.isNotEmpty())
        Log.i("RoomScroll", "rooms=10000 updates=400 index=$startIndex..$endIndex elapsedMs=${SystemClock.elapsedRealtime() - start} " +
            "frames=${values.size} over16ms=${values.count { it > 16666667 }} p95us=${values[(values.size - 1) * 95 / 100] / 1000} " +
            "maxSamplePssKiB=$maxPss droppedReports=${droppedReports.get()}")
    }
}
