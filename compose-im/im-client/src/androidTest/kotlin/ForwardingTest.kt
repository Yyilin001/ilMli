package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class ForwardingTest {
    private val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val directory = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
    private fun api(id: Identity = owner) = Forwarding(id, directory) { _, _ -> error("Unexpected network request") }

    @Test fun orderedBoundsAndReservationsSurviveRestart() = runBlocking {
        val sources = MutableList(100) { ForwardSource(UUID.randomUUID(), UUID.randomUUID(), 1) }
        val targets = MutableList(10) { UUID.randomUUID() }
        val first = sources.first()
        val target = targets.first()
        val plan = ForwardPlan(sources, targets)
        assertThrows(IllegalArgumentException::class.java) { ForwardPlan(sources + first.copy(message = UUID.randomUUID()), targets) }
        assertThrows(IllegalArgumentException::class.java) { ForwardPlan(sources, targets + UUID.randomUUID()) }
        assertThrows(IllegalArgumentException::class.java) { ForwardPlan(listOf(first, first.copy(revision = 2)), targets) }
        assertThrows(IllegalArgumentException::class.java) { ForwardPlan(sources, listOf(target, target)) }
        sources.clear()
        targets.clear()
        api().enqueue(plan)
        val restored = api().pending().single()
        assertEquals(100, restored.sources.size)
        assertEquals(10, restored.targets.size)
        assertEquals(first, restored.sources.first())
        assertEquals(target, restored.targets.first())
        val collision = ForwardPlan(listOf(first.copy(revision = 2)), listOf(target))
        assertTrue(runCatching { api().enqueue(collision) }.exceptionOrNull() is OverlappingForward)
        assertTrue(api(owner.copy(device = UUID.randomUUID())).pending().isEmpty())
        assertTrue(api(owner.copy(user = UUID.randomUUID())).pending().isEmpty())
    }

    @Test fun migratesSingleForwardWithoutChangingItsIdentity() = runBlocking {
        val source = ForwardSource(UUID.randomUUID(), UUID.randomUUID(), 7)
        val target = UUID.randomUUID()
        val op = UUID.randomUUID()
        val file = File(directory, "forward-${owner.user}-${owner.device}.sqlite")
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("CREATE TABLE jobs(room TEXT,message TEXT,revision INTEGER,target TEXT,operation TEXT UNIQUE,deadline INTEGER)")
            db.execSQL("INSERT INTO jobs VALUES(?,?,?,?,?,?)", arrayOf<Any>(source.room.toString(), source.message.toString(),
                source.revision, target.toString(), op.toString().uppercase(), 12345L))
        }
        repeat(2) {
            val plan = api().pending().single()
            assertEquals(listOf(source), plan.sources)
            assertEquals(listOf(target), plan.targets)
            assertEquals(op, plan.operation)
            assertEquals(12345L, plan.deadline)
        }
    }
}
