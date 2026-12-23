package com.composeim.client

import android.os.Debug
import android.os.SystemClock.elapsedRealtimeNanos
import android.util.Log
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.*
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.ceil
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Test

/** Same message bodies, batch sizes and ABBA write schedule as MessageSearchBenchmark.swift. */
class HistoryIndexLoadTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val id = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val room = UUID.randomUUID()
    private val history = RoomHistory(context, id)
    private val total = 10_000L

    private fun event(n: Long): GroupEvent {
        val detail = if (n % 100 == 0L) "核对清单和附件。".repeat(50) else "请确认时间 👩🏽‍💻"
        val body = if (n > total) "增量待查 $n" else "项目群的更新 ＡＢＣ-$n $detail"
        val message = RoomMessageAcceptedPayload.newBuilder().setRoomId(room.wireBytes())
            .setMessageId(UUID(3, n).wireBytes()).setRoomSequence(n).setMessageRevision(1)
            .setSenderUserId(id.user.wireBytes()).setServerCreatedAtMs(1_750_000_000_000L + n).setText(body)
        return GroupEvent.newBuilder().setSourceEventId(UUID(4, n).wireBytes()).setRoomSequence(n)
            .setPayload(RoomEventPayload.newBuilder().setMessageAccepted(message)).build()
    }

    private suspend fun write(events: List<GroupEvent>) {
        val end = events.last().roomSequence
        check(history.synchronize(room, 100) { request ->
            check(request.afterRoomSequence + 1 == events.first().roomSequence)
            GroupEventPage.newBuilder().setRoomId(room.wireBytes()).addAllEvents(events).setNextRoomSequence(end).build()
        } == end)
    }

    private suspend fun page(query: String, limit: Int = 50) =
        history.searchPages(query, room, HistoryFilter.TEXT, size = limit).first().hits

    private fun List<Long>.p95Ms() = sorted()[ceil(size * 0.95).toInt() - 1] / 1_000_000.0

    @Test fun restoredAccountBuildsIndexBeforeFirstQuery() = runBlocking<Unit> {
        for (start in 1L..total step 100) write((start until start + 100).map(::event))
        val restored = RoomHistory(context, id)
        val start = elapsedRealtimeNanos()
        val worker = launch { restored.maintainSearchIndex() }
        try {
            val file = historyFile(context.noBackupFilesDir, id)
            android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null,
                android.database.sqlite.SQLiteDatabase.OPEN_READONLY).use { db ->
                withTimeout(60_000) {
                    while (db.rawQuery("SELECT 1 FROM search_pending LIMIT 1", null).use { it.moveToFirst() }) delay(25)
                }
            }
            val ready = elapsedRealtimeNanos()
            check(page("abc-10000").single().message == UUID(3, total))
            val first = elapsedRealtimeNanos()
            Log.i("IndexLoad", "preparedMs=${(ready - start) / 1e6} preparedFirstMs=${(first - ready) / 1e6}")
        } finally { worker.cancelAndJoin() }
    }

    @Test fun writesAndSearches() = runBlocking<Unit> {
        for (start in 1L..total step 100) write((start until start + 100).map(::event))
        val initial = elapsedRealtimeNanos()
        check(page("abc-10000").single().message == UUID(3, total))
        val cold = (elapsedRealtimeNanos() - initial) / 1_000_000.0
        Log.i("IndexLoad", "coldMs=$cold indexBytes=${testIndex(context, id).length()} pssKiB=${Debug.getPss()}")
        val worker = launch { history.maintainSearchIndex() }
        try {
            measureContinuousLoad()
        } finally { worker.cancelAndJoin() }
    }

    private suspend fun measureContinuousLoad() = coroutineScope {
        val burst = 50
        val commits = 60
        val first = mutableListOf<Long>()
        repeat(65) {
            val start = elapsedRealtimeNanos()
            val hits = page("的")
            if (it >= 5) first.add(elapsedRealtimeNanos() - start)
            check(hits.map { hit -> hit.message.leastSignificantBits } == (total downTo total - 49).toList())
        }
        val writer = async(Dispatchers.Default) {
            val started = mutableMapOf<Long, Long>()
            for (n in total + 1..total + burst) {
                val batch = listOf(event(n))
                started[n] = elapsedRealtimeNanos()
                write(batch)
                delay(25)
            }
            started
        }
        val observed = mutableMapOf<Long, Long>()
        withTimeout(30_000) {
            while (observed.size < burst) {
                val rows = page("增量待查", 100)
                val now = elapsedRealtimeNanos()
                for (row in rows) observed.putIfAbsent(row.message.leastSignificantBits, now)
                delay(20)
            }
        }
        val delays = writer.await().map { (seq, started) -> observed.getValue(seq) - started }
        Log.i("IndexLoad", "firstPageP95Ms=${first.p95Ms()} visibleP95Ms=${delays.p95Ms()} observed=${observed.size}")
        val idle = mutableListOf<Long>()
        val loaded = mutableListOf<Long>()
        val pages = AtomicInteger()
        for ((round, searching) in listOf(false, true, true, false).withIndex()) {
            val ready = CompletableDeferred<Unit>()
            val reader = if (!searching) null else launch(Dispatchers.Default) {
                while (isActive) {
                    check(page("核对").size == 50)
                    pages.incrementAndGet()
                    ready.complete(Unit)
                }
            }
            try {
                if (reader != null) ready.await()
                for (i in 1..commits) {
                    val batch = listOf(event(total + burst + round * commits + i))
                    val start = elapsedRealtimeNanos()
                    write(batch)
                    (if (searching) loaded else idle).add(elapsedRealtimeNanos() - start)
                    delay(8)
                }
            } finally { reader?.cancelAndJoin() }
        }
        val cancellation = mutableListOf<Long>()
        repeat(30) {
            val task = launch(Dispatchers.Default) { page("的", 100) }
            delay(1)
            val start = elapsedRealtimeNanos()
            task.cancelAndJoin()
            cancellation.add(elapsedRealtimeNanos() - start)
        }
        check(page("增量待查", 500).map { it.message.leastSignificantBits } ==
            (total + burst + commits * 4 downTo total + 1).toList())
        Log.i("IndexLoad", "idleP95Ms=${idle.p95Ms()} loadedP95Ms=${loaded.p95Ms()} pages=${pages.get()} cancelP95Ms=${cancellation.p95Ms()}")
    }
}
