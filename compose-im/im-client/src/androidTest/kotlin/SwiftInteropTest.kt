package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

class SwiftInteropTest {
    @Test fun swiftToAndroidAndBack(): Unit = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("swiftRoom"))
        val room = UUID.fromString(args.getString("swiftRoom"))
        val message = UUID.fromString(args.getString("swiftMessage"))
        val sender = UUID.fromString(args.getString("swiftUser"))
        val suffix = checkNotNull(args.getString("fixture"))
        require(suffix.matches(Regex("[a-f0-9]{16}")))
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        val client = AccountClient.create(context, base, "localhost", args.getString("gatewayPort")!!.toInt(), fixtureTrust(args))
        val id = client.signIn("android$suffix", "isolated-e2e-password")
        try {
            client.withRealtime { session ->
                val history = RoomHistory(context, id)
                history.loadTail(session, room)
                val row = history.messages(room).single { it.id == message }
                assertEquals(sender, row.sender)
                assertEquals("local-gateway-smoke-message", row.text)
                assertEquals(row.sequence, history.markRead(session, room, row.sequence))
                val outbox = MessageOutbox(context, id)
                val receipt = outbox.deliver(session, outbox.enqueue(room, row.text, reply = message)) as Delivery.Sent
                assertTrue(receipt.sequence > row.sequence)
                android.util.Log.i("IMSwiftFixture", "$suffix ${receipt.message}")
            }
        } finally { client.signOut() }
    }
}
