package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.Envelope
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

/** The host force-stops only this disposable instrumentation APK at the acceptance boundary. */
class ProcessRecoveryTest {
    @Test fun resumeAfterKill() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        val name = args.getString("fixture")
        assumeTrue(name != null)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val tls = fixtureTrust(args)
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        fun client(namespace: String) = AccountClient(CredentialVault(context, namespace), AccountHttp(base, tls),
            RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), tls))
        val sender = client("a$name")
        val peer = client("b$name")
        if (args.getString("phase") == "send") {
            val password = UUID.randomUUID().toString()
            val id = sender.signIn("user_$name", password, Registration("im$name", "发送端"))
            val target = client("tablet$name").signIn("user_$name", password)
            val revocation = sender.devices(id).prepare(target.device)
            val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接收端"))
            val first = sender.contacts(id)
            val second = peer.contacts(other)
            first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(id.user), ContactAction.ACCEPT))
            val room = first.openDirectRoom(ContactCommand(id.user, other.user, null, 0))
            val edits = sender.nameEdits(id)
            val alias = edits.enqueue(edits.read(NameTarget(NameKind.ALIAS, other.user)), "中断前的备注")
            val creation = GroupCreation(id.user, "进程恢复群", listOf(other.user))
            sender.groupCreations(id).enqueue(creation)
            assertNull(sender.groupCreations(target).pending())
            assertNull(peer.groupCreations(other).pending())
            val group = sender.groups(id).create(creation)
            check(context.getSharedPreferences("fixture", 0).edit()
                .putString("creation", creation.operation.toString()).putString("createdRoom", group.toString()).commit())
            val nickname = edits.enqueue(edits.read(NameTarget(NameKind.NICKNAME, group)), "中断前的昵称")
            // Accept the alias without settling its local row. Leave the nickname unsent.
            val receipt = sender.aliases(id).update(AliasChange(AliasSnapshot(id.user, other.user, null, null),
                alias.draft, alias.operation, alias.deadline))
            assertEquals(1L, receipt.revision)
            assertTrue(sender.nameEdits(target).pending().isEmpty())
            assertTrue(peer.nameEdits(other).pending().isEmpty())
            check(context.getSharedPreferences("fixture", 0).edit()
                .putString("alias", alias.operation.toString()).putString("nickname", nickname.operation.toString()).commit())
            val settings = sender.preferences(id)
            val old = settings.read(PreferenceKind.READ_RECEIPTS)
            val change = PreferenceChange(old, PrivacySetting.ReadReceipts(false, true))
            val unsubmitted = PreferenceChange(settings.read(PreferenceKind.LIVE_ACTIVITY), PrivacySetting.LiveActivity(false, false))
            settings.enqueue(unsubmitted)
            val expired = PreferenceChange(settings.read(PreferenceKind.FRIEND_REQUESTS), PrivacySetting.FriendRequests(false),
                deadline = System.currentTimeMillis() - 1000)
            settings.enqueue(expired)
            check(context.getSharedPreferences("fixture", 0).edit()
                .putString("privacy", change.operation.toString()).putString("unsubmitted", unsubmitted.operation.toString()).commit())
            val queue = MessageOutbox(context, id)
            // Leave the group index eviction pending until the first query in the new process.
            val removed = sender.groups(id).create(GroupCreation(id.user, "撤权恢复", listOf(other.user)))
            val revision = sender.withRealtime { session ->
                check(queue.deliver(session, queue.enqueue(removed, "仅限在群成员")) is Delivery.Sent)
                sender.groups(id).members(session, removed).revision
            }
            val member = PersonalSync(context, other)
            val cache = RoomHistory(context, other)
            val query = com.composeim.search.SearchRequest("仅限在群成员", group = removed.toString())
            peer.withRealtime { session ->
                member.synchronize(session)
                cache.synchronize(session, removed)
                assertEquals(1, cache.withSearch { search(query) }.hits.size)
                val remove = GroupCommand(removed, GroupEdit.Moderate(other.user, revision))
                check(sender.groupAdmin(id).apply(remove) is GroupResult.Saved)
                kotlinx.coroutines.withTimeout(25000) {
                    do {
                        member.synchronize(session)
                        if (member.conversationDetails()[removed]?.groupRevoked == true) break
                        delay(150)
                    } while (true)
                }
                assertTrue(cache.messages(removed).isEmpty())
            }
            check(context.getSharedPreferences("fixture", 0).edit().putString("removed", removed.toString()).commit())
            val row = queue.enqueue(room, "进程恢复 $name")
            val conversations = sender.conversationEdits(id)
            val pinned = ConversationChange(group, true, true, System.currentTimeMillis() + 28_800_000, 0)
            val archive = ConversationChange(room, false, true, 0, 0)
            assertTrue(conversations.enqueue(pinned))
            assertTrue(conversations.enqueue(archive))
            assertTrue(sender.conversationEdits(target).pending().isEmpty())
            assertTrue(peer.conversationEdits(other).pending().isEmpty())
            check(context.getSharedPreferences("fixture", 0).edit().putString("pinned", pinned.operation.toString())
                .putLong("until", pinned.muteUntilMillis).putString("archive", archive.operation.toString()).commit())
            sender.withRealtime { session ->
                // The gateway commits the group command but the local queue never receives the result.
                assertTrue(pinned.submit(session))
                queue.deliver(row) { body ->
                    val accepted = session.request(body, Envelope.BodyCase.MESSAGE_SEND_OPERATION_RESULT)
                        .messageSendOperationResult.receipt.accepted
                    check(accepted.roomSequence > 0)
                    // Persist the receiving timeline but leave the index import pending.
                    val history = RoomHistory(context, other)
                    peer.withRealtime { history.synchronize(it, room) }
                    assertEquals(row.text, history.messages(room).single().text)
                    val proof = context.getSharedPreferences("fixture", 0)
                    check(proof.edit().putString("id", android.util.Base64.encodeToString(
                        accepted.messageId.toByteArray(), android.util.Base64.NO_WRAP)).commit())
                    check(proof.edit().putString("operation", revocation.operation.toString()).commit())
                    val interrupted = Devices(id, context.noBackupFilesDir) { path, payload ->
                        check(path.endsWith("/submit"))
                        val result = AccountHttp(base, tls).authorized(path, payload, sender.token(id),
                            id.device.toString().uppercase(), "POST")
                        check(result.getJSONObject("receipt").getJSONObject("_0").getJSONObject("outcome").has("revoked"))
                        // Kill after the server commits but before the SDK can consume the receipt.
                        val privacy = Preferences(id, PersonalSync(context, id)) { route, body ->
                            check(route.endsWith("/submit"))
                            val applied = AccountHttp(base, tls).authorized(route, body, sender.token(id),
                                id.device.toString().uppercase(), "POST")
                            check(applied.getJSONObject("receipt").getJSONObject("_0").getJSONObject("outcome").has("applied"))
                            InstrumentationRegistry.getInstrumentation().sendStatus(2, android.os.Bundle().apply {
                                putString("boundary", "accepted")
                            })
                            delay(60_000)
                            error("host did not terminate the process")
                        }
                        privacy.update(change)
                        error("unexpected preference completion")
                    }
                    interrupted.revoke(revocation)
                    error("unexpected delivery completion")
                }
            }
            error("unexpected return before termination")
        }
        check(args.getString("phase") == "restore")
        val id = checkNotNull(sender.restore())
        val other = checkNotNull(peer.restore())
        val settings = sender.preferences(id)
        val work = settings.pending().associate { it.change.setting.kind to it.change }
        assertEquals(3, work.size)
        assertTrue(peer.preferences(other).pending().isEmpty())
        val proof = context.getSharedPreferences("fixture", 0)
        val removed = UUID.fromString(checkNotNull(proof.getString("removed", null)))
        val removedQuery = com.composeim.search.SearchRequest("仅限在群成员", group = removed.toString())
        val namespace = "rooms-${other.user}-${other.device}"
        com.composeim.search.SearchIndex.open(context, namespace, com.composeim.search.TextMode.COMPATIBILITY_CASE_INSENSITIVE).use {
            assertEquals(1, it.search(removedQuery).hits.size)
        }
        assertTrue(PersonalSync(context, other).conversationDetails().getValue(removed).groupRevoked)
        val cache = RoomHistory(context, other)
        assertTrue(cache.messages(removed).isEmpty())
        assertTrue(cache.withSearch { search(removedQuery) }.hits.isEmpty())
        com.composeim.search.SearchIndex.open(context, namespace, com.composeim.search.TextMode.COMPATIBILITY_CASE_INSENSITIVE).use {
            assertTrue(it.search(removedQuery).hits.isEmpty())
        }
        val creationQueue = sender.groupCreations(id)
        val command = checkNotNull(creationQueue.pending()).command
        assertEquals(proof.getString("creation", null), command.operation.toString())
        assertEquals(listOf(other.user), command.members)
        assertEquals(proof.getString("createdRoom", null), creationQueue.resume(command.operation).toString())
        assertNull(creationQueue.pending())
        for (cancel in listOf(true, false)) {
            val unseen = GroupCreation(id.user, "不应创建", emptyList(),
                deadline = System.currentTimeMillis() + if (cancel) 90000L else -5000L)
            creationQueue.enqueue(unseen)
            if (cancel) creationQueue.cancel(unseen.operation)
            val restoredQueue = sender.groupCreations(id)
            assertEquals(cancel, restoredQueue.pending()?.cancelling)
            val result = runCatching { restoredQueue.resume(unseen.operation) }.exceptionOrNull()
            check(result is GroupCreationRejected && result.reason in setOf("closed", "submissionExpired"))
            assertNull(restoredQueue.pending())
        }
        val conversations = sender.conversationEdits(id)
        val outstanding = conversations.pending()
        assertEquals(2, outstanding.size)
        val pinned = outstanding.single { it.operation.toString() == proof.getString("pinned", null) }
        val archive = outstanding.single { it.operation.toString() == proof.getString("archive", null) }
        assertEquals(proof.getLong("until", -1), pinned.muteUntilMillis)
        assertTrue(conversations.execute(pinned, retry = true) { error("Repeated a committed conversation command") })
        val local = PersonalSync(context, id)
        val confirmed = local.conversationDetails().getValue(pinned.room)
        assertTrue(confirmed.pinned && confirmed.archived && confirmed.muteUntilMillis == pinned.muteUntilMillis)
        assertEquals(1L, confirmed.revision)
        var submissions = 0
        sender.withRealtime { session ->
            assertTrue(conversations.execute(archive, retry = true) { submissions++; archive.submit(session) })
            assertEquals(1, submissions)
            val absent = pinned.copy(revision = 1, pinned = false, operation = UUID.randomUUID(),
                deadline = System.currentTimeMillis() - 1)
            conversations.enqueue(absent)
            assertFalse(conversations.execute(absent, retry = true) { error("Submitted expired change") })
            val conflict = pinned.copy(operation = UUID.randomUUID(), pinned = false)
            conversations.enqueue(conflict)
            assertFalse(conflict.submit(session))
            assertFalse(conversations.execute(conflict, retry = true) { error("Resubmitted a rejected change") })
            local.synchronize(session, requireSnapshot = true)
        }
        assertTrue(conversations.pending().isEmpty())
        val synced = local.conversationDetails()
        val groupState = synced.getValue(pinned.room)
        assertTrue(groupState.pinned && groupState.archived && groupState.muteUntilMillis == pinned.muteUntilMillis)
        assertEquals(1L, groupState.revision)
        assertTrue(synced.getValue(archive.room).archived)
        assertEquals(1L, synced.getValue(archive.room).revision)
        val accepted = work.getValue(PreferenceKind.READ_RECEIPTS)
        val unsent = work.getValue(PreferenceKind.LIVE_ACTIVITY)
        val expired = work.getValue(PreferenceKind.FRIEND_REQUESTS)
        assertEquals(proof.getString("privacy", null), accepted.operation.toString())
        assertEquals(proof.getString("unsubmitted", null), unsent.operation.toString())
        val calls = mutableListOf<String>()
        val resume = Preferences(id, PersonalSync(context, id)) { route, body ->
            calls.add(body!!.optString("action", "submit"))
            AccountHttp(base, tls).authorized(route, body, sender.token(id), id.device.toString().uppercase(), "POST")
        }
        assertEquals(accepted.previous.revision + 1, resume.resume(accepted).revision)
        assertEquals(listOf("query"), calls.toList())
        assertEquals(unsent.setting, resume.resume(unsent).setting)
        assertEquals(listOf("query", "query", "submit"), calls.toList())
        val closed = runCatching { resume.resume(expired) }.exceptionOrNull() as PreferenceRejected
        assertEquals("closed", closed.reason)
        assertEquals("closeIfAbsent", calls.last())
        assertEquals(expired.previous, settings.read(expired.setting.kind))
        assertEquals(accepted.setting, settings.read(accepted.setting.kind).setting)
        assertEquals(unsent.setting, settings.read(unsent.setting.kind).setting)
        assertTrue(settings.pending().isEmpty())
        val edits = sender.nameEdits(id)
        val names = edits.pending()
        assertEquals(2, names.size)
        for (edit in names) {
            val alias = edit.baseline.target.kind == NameKind.ALIAS
            val key = if (alias) "alias" else "nickname"
            val draft = if (alias) "中断前的备注" else "中断前的昵称"
            assertEquals(context.getSharedPreferences("fixture", 0).getString(key, null), edit.operation.toString())
            assertEquals(draft, edit.draft)
            val before = edits.read(edit.baseline.target)
            if (alias) assertEquals(draft, before.name) else assertNull(before.revision)
            val saved = checkNotNull(edits.execute(edit, retry = true))
            assertEquals(1L, saved.revision)
            assertEquals(draft, saved.name)
            assertEquals(saved, edits.read(edit.baseline.target))
            val abandoned = edits.enqueue(saved, "取消这次提交")
            assertNull(edits.execute(abandoned, close = true))
            assertEquals(saved, edits.read(edit.baseline.target))
        }
        assertTrue(edits.pending().isEmpty())
        val devices = sender.devices(id)
        val pending = checkNotNull(devices.pending())
        assertEquals(context.getSharedPreferences("fixture", 0).getString("operation", null), pending.operation.toString())
        assertEquals(listOf(checkNotNull(client("tablet$name").restore()).device), pending.targets)
        assertTrue(devices.revoke(pending, recover = true))
        assertNull(devices.pending())
        assertTrue(devices.list().single().current)
        val queue = MessageOutbox(context, id)
        val row = queue.pending().single()
        val sent = sender.withRealtime { queue.deliver(it, row) } as Delivery.Sent
        assertEquals(context.getSharedPreferences("fixture", 0).getString("id", null),
            android.util.Base64.encodeToString(sent.message.wireBytes().toByteArray(), android.util.Base64.NO_WRAP))
        assertTrue(queue.pending().isEmpty())
        val history = RoomHistory(context, other)
        val query = com.composeim.search.SearchRequest("进程恢复", group = row.room.toString())
        history.withSearch { assertEquals(sent.message.toString(), search(query).hits.single().document.id) }
        deleteTestIndex(context, other)
        history.withSearch { assertEquals(sent.message.toString(), search(query).hits.single().document.id) }
        peer.withRealtime { history.synchronize(it, row.room) }
        history.withSearch { assertEquals(sent.message.toString(), search(query).hits.single().document.id) }
        val message = history.messages(row.room).single()
        assertEquals(sent.message, message.id)
        assertEquals(sent.sequence, message.sequence)
        assertEquals("进程恢复 $name", message.text)
        sender.signOut()
        peer.signOut()
        Unit
    }
}
