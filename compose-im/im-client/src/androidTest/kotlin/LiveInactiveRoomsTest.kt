package com.composeim.client

import android.os.Bundle
import android.os.Debug
import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import java.net.URL
import java.security.MessageDigest
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.first
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

class LiveInactiveRoomsTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private fun report(value: String) = instrumentation.sendStatus(2, Bundle().apply { putString("liveRooms", value) })

    // Seed through the public API. After throttling, reconcile the same creation
    // operation before attempting further writes, including when append was interrupted.
    private suspend fun createRoom(groups: Groups, command: GroupCreation): UUID {
        var attempts = 0
        while (true) {
            try {
                return groups.create(command, recover = attempts > 0)
            } catch (error: AccountFailure) {
                val wait = error.retryAfterSeconds ?: 3L
                if (error.status !in setOf(429, 503) || ++attempts > 5 || wait !in 1..60) throw error
                report("creationStatus=${error.status} retrySeconds=$wait")
                delay(wait * 1000)
            }
        }
    }

    @Test fun acrossConnections() = runBlocking<Unit> {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("liveCount"))
        val count = args.getString("liveCount")!!.toInt()
        require(count in 4..1000)
        val tag = args.getString("fixture")!!
        val tls = fixtureTrust(args)
        fun client(prefix: String) = AccountClient(CredentialVault(context, prefix + tag),
            AccountHttp(URL("https://localhost:" + args.getString("accountPort")!!.toInt()), tls),
            RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), tls))
        val receiver = client("reader")
        val seed = args.getString("phase") == "seed"
        val member = if (seed) {
            val reader = receiver.signIn("read_$tag", UUID.randomUUID().toString(), Registration("r$tag", "读者"))
            val sender = client("writer")
            val owner = sender.signIn("send_$tag", UUID.randomUUID().toString(), Registration("w$tag", "作者"))
            val outbox = MessageOutbox(context, owner)
            val groups = sender.groups(owner)
            sender.withRealtime { session ->
                val drain = launch { session.pushes.collect() }
                try {
                    for (i in 1..count) {
                        val room = createRoom(groups, GroupCreation(owner.user, "恢复 $i", listOf(reader.user)))
                        val sent = outbox.deliver(session, outbox.enqueue(room, "恢复 $room"))
                        check(sent is Delivery.Sent && sent.sequence == 2L) { "Send $i returned $sent" }
                        if (i % 50 == 0) report("created=$i")
                    }
                } finally { drain.cancelAndJoin() }
            }
            reader
        } else {
            check(args.getString("phase") == "resume")
            checkNotNull(receiver.restore())
        }

        val personal = PersonalSync(context, member)
        val history = RoomHistory(context, member)
        val prior = history.roomCursors()
        assertEquals(if (seed) 0 else count / 4, prior.size)
        val limit = if (seed) count / 4 else count - prior.size
        val start = SystemClock.elapsedRealtime()
        val bytes = Debug.getRuntimeStat("art.gc.bytes-allocated").toLong()
        var pss = Debug.getPss()
        val seen = mutableSetOf<UUID>()
        val statuses = receiver.withRealtime { session ->
            val drain = launch { session.pushes.collect() }
            try {
                val directory = RoomDirectory(session)
                directory.subscribe()
                personal.synchronize(session)
                val entries = directory.list()
                assertEquals(count, entries.size)
                val states = directory.status(entries)
                // Directory and personal projections advance independently after group creation.
                var details = personal.conversationDetails()
                withTimeout(15_000) {
                    while (entries.any { it.room !in details }) {
                        report("waitingForDetails=${entries.count { it.room !in details }}")
                        delay(500)
                        personal.synchronize(session)
                        details = personal.conversationDetails()
                    }
                }
                val rows = entries.map { entry ->
                    val state = states.getValue(entry.room)
                    check(state is ConversationStatus.Ready && state.head == 2L && state.unreadCount == 1 &&
                        state.readThrough == 1L && state.preview?.text == "恢复 ${entry.room}") { "Invalid room state $state" }
                    Conversation(entry, state, details.getValue(entry.room))
                }
                history.saveDirectory(rows)
                val updates = Channel<List<Conversation>>(Channel.CONFLATED)
                updates.send(rows)
                val ready = SystemClock.elapsedRealtime()
                report("directoryMs=${ready - start} rooms=${rows.size} prior=${prior.size}")
                withTimeout(300_000) {
                    recoverInactiveRooms(updates, MutableStateFlow(null), history::roomCursors, personal::roomHeads) { room ->
                        assertFalse(room in prior)
                        val through = history.recoverPage(session, room)
                        assertEquals(2L, through)
                        assertTrue(seen.add(room))
                        if (seen.size % 50 == 0 || seen.size == limit) pss = maxOf(pss, Debug.getPss())
                        if (seen.size == limit) updates.close()
                        through
                    }
                }
                val elapsed = SystemClock.elapsedRealtime() - ready
                val allocated = Debug.getRuntimeStat("art.gc.bytes-allocated").toLong() - bytes
                report("pages=${seen.size} recoveryMs=$elapsed allocated=$allocated maxSamplePssKiB=$pss")
                assertEquals(limit, seen.size)
                states
            } finally { drain.cancelAndJoin() }
        }
        val expected = prior.keys + seen
        assertEquals(expected.associateWith { 2L }, history.roomCursors())
        if (!seed) {
            assertEquals(statuses.keys, expected)
            val digest = MessageDigest.getInstance("SHA-256")
            for (room in expected.sortedBy { it.toString() }) {
                val message = history.messages(room).single()
                val preview = (statuses.getValue(room) as ConversationStatus.Ready).preview!!
                assertEquals(preview.message, message.id)
                assertEquals(preview.sender, message.sender)
                assertEquals("恢复 $room", message.text)
                assertEquals(2L, message.sequence)
                digest.update("$room ${message.id} ${message.sender}\n".encodeToByteArray())
            }
            receiver.withRealtime { session ->
                val directory = RoomDirectory(session)
                directory.subscribe()
                assertEquals(statuses, directory.status(directory.list()))
            }
            // Exercise the normal online client with no explicit refresh or selected room.
            val sender = client("writer")
            val owner = checkNotNull(sender.restore())
            val outbox = MessageOutbox(context, owner)
            val target = expected.minBy { it.toString() }
            val feed = MessagingClient(context, receiver, member)
            val job = launch { feed.run() }
            try {
                withTimeout(60_000) {
                    feed.state.first { it.online && it.rooms.size == count }
                    val monitor = launch { feed.state.collect { check(it.online && it.activeRoom == null) } }
                    try {
                        sender.withRealtime { session ->
                            val text = "在线 $target"
                            val item = outbox.enqueue(target, text)
                            val beforeSend = SystemClock.elapsedRealtime()
                            val sent = outbox.deliver(session, item) as Delivery.Sent
                            assertEquals(3L, sent.sequence)
                            val updated = feed.state.first { inbox ->
                                inbox.rooms.any { row -> row.entry.room == target &&
                                    (row.status as? ConversationStatus.Ready)?.preview?.message == sent.message }
                            }
                            val status = updated.rooms.single { it.entry.room == target }.status as ConversationStatus.Ready
                            assertEquals(2, status.unreadCount)
                            assertEquals(1L, status.readThrough)
                            assertEquals(text, status.preview?.text)
                            while (feed.history.roomCursors()[target] != 3L) delay(100)
                            val messages = feed.history.messages(target)
                            assertEquals(2, messages.size)
                            val latest = messages.single { it.id == sent.message }
                            assertEquals(owner.user, latest.sender)
                            assertEquals(text, latest.text)
                            assertEquals(3L, latest.sequence)
                            digest.update("$target ${latest.id} ${latest.sender}\n".encodeToByteArray())
                            report("onlineMs=${SystemClock.elapsedRealtime() - beforeSend}")
                        }
                    } finally { monitor.cancelAndJoin() }
                }
            } finally { job.cancelAndJoin() }
            report("verified=" + digest.digest().joinToString("") { "%02x".format(it) })
        }
    }
}
