package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

// Independent APK so a withdrawal cannot restart the reader or replace its saved task.
class FilePeerTest {
    @Test fun exchange() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("filePhase"))
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = checkNotNull(args.getString("fixture"))
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        fun client(prefix: String) = AccountClient(CredentialVault(context, prefix + name),
            AccountHttp(base, fixtureHttpTrust(args)),
            RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), fixtureTrust(args)))
        val sender = client("sender")
        val favorite = args.getString("favorite") == "true"
        val phase = args.getString("filePhase")
        val target = UUID.nameUUIDFromBytes(name.encodeToByteArray())
        if (phase == "remove") {
            val owner = checkNotNull(sender.restore())
            val roster = sender.withRealtime { session ->
                val group = RoomDirectory(session).list().single { it.kind == ConversationKind.GROUP }
                sender.groups(owner).members(session, group.room)
            }
            val reader = roster.roles.keys.single { it != owner.user }
            check(sender.groupAdmin(owner).apply(GroupCommand(roster.room,
                GroupEdit.Moderate(reader, roster.revision))) is GroupResult.Saved)
            sender.signOut()
        } else if (phase == "seed") {
            val account = client("reader")
            val other = account.signIn("read_$name", "isolated-e2e-password", Registration("read$name", "读者"))
            val owner = sender.signIn("send_$name", UUID.randomUUID().toString(), Registration("send$name", "文件搭档"))
            if (args.getString("search") == "true") {
                val room = sender.groups(owner).create(GroupCreation(owner.user, "恢复归档群", listOf(other.user)))
                val messages = MessageOutbox(context, owner)
                sender.withRealtime { check(messages.deliver(it, messages.enqueue(room, "MinutesAlpha")) is Delivery.Sent) }
                account.withRealtime { check(ConversationChange(room, false, true, 0, 0).submit(it)) }
                account.signOut()
                return@runBlocking
            }
            val a = sender.contacts(owner)
            val b = account.contacts(other)
            a.change(a.prepare(a.state(other.user), ContactAction.REQUEST))
            b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
            val room = a.openDirectRoom(ContactCommand(owner.user, other.user, null, 0))
            val outbox = MessageOutbox(context, owner)
            val resources = sender.resources(owner)
            val export = args.getString("export") == "true"
            val count = if (favorite) 1 else if (export) 3 else 42
            for (batch in (1..count).chunked(7)) {
                val files = batch.map { n ->
                    val filename = if (favorite || export) "im-$name-$n.txt" else "fixture-$n.txt"
                    resources.upload(AttachmentUpload(room, filename, "text/plain"),
                        "restored text $n".encodeToByteArray())
                }
                val pending = outbox.enqueue(room, "文件批次 ${batch.first()}", files)
                val message = sender.withRealtime { (outbox.deliver(it, pending) as Delivery.Sent).message }
                if (favorite) account.favorites(other).save(target, FavoriteSource(room, message, 1))
            }
            if (!favorite) account.signOut()
        } else if (phase == "delete") {
            val account = client("reader")
            val api = account.favorites(checkNotNull(account.restore()))
            api.delete(target)
            val remaining = api.list(limit = 100).items
            check(remaining.size == 51 && remaining.none { it.id == target })
            account.signOut()
        } else {
            check(phase == "withdraw" || phase == "move")
            val owner = checkNotNull(sender.restore())
            val history = RoomHistory(context, owner)
            val room = sender.withRealtime { session ->
                RoomDirectory(session).list().single { it.kind == ConversationKind.DIRECT }.room.also {
                    history.synchronize(session, it)
                }
            }
            val message = history.messages(room).single { it.text == "文件批次 1" }
            check(sender.mutations(owner).submit(Mutation(owner.user, room, message.id, message.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
            if (phase == "move") {
                val account = client("reader")
                val api = account.favorites(checkNotNull(account.restore()))
                val outbox = MessageOutbox(context, owner)
                val pending = outbox.enqueue(room, "后续收藏")
                val next = sender.withRealtime { (outbox.deliver(it, pending) as Delivery.Sent).message }
                repeat(51) { api.save(UUID.randomUUID(), FavoriteSource(room, next, 1)) }
                val first = api.list()
                check(first.items.size == 50 && first.items.none { it.id == target })
                val second = api.list(checkNotNull(first.next))
                check(second.items.size == 2 && second.items.last().id == target)
            }
            sender.signOut()
        }
        Unit
    }
}
