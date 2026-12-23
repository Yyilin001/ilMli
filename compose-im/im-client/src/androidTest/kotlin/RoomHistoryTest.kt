package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.InvalidFrame
import com.composeim.search.SearchRequest
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.*
import java.util.UUID
import org.json.JSONObject
import org.json.JSONArray
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.job
import kotlinx.coroutines.flow.single
import kotlinx.coroutines.flow.toList
import org.junit.Assert.*
import org.junit.Test

class RoomHistoryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val id = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val room = UUID.randomUUID()
    private val message = UUID.randomUUID()
    private fun history() = RoomHistory(context, id)
    private fun event(seq: Long, payload: RoomEventPayload.Builder) = GroupEvent.newBuilder()
        .setSourceEventId(UUID.randomUUID().wireBytes()).setRoomSequence(seq).setPayload(payload).build()
    private fun accepted() = event(1, RoomEventPayload.newBuilder().setMessageAccepted(
        RoomMessageAcceptedPayload.newBuilder().setRoomId(room.wireBytes()).setMessageId(message.wireBytes())
            .setRoomSequence(1).setMessageRevision(1).setSenderUserId(id.user.wireBytes())
            .setServerCreatedAtMs(100).setText("初始消息")))
    private fun edit(seq: Long, target: UUID = room) = event(seq, RoomEventPayload.newBuilder().setMessageEdited(
        RoomMessageEditedPayload.newBuilder().setRoomId(target.wireBytes()).setMessageId(message.wireBytes())
            .setRoomSequence(seq).setMessageRevision(seq).setText("新正文")))
    private fun page(vararg events: GroupEvent, more: Boolean = false) = GroupEventPage.newBuilder()
        .setRoomId(room.wireBytes()).addAllEvents(events.toList()).setHasMore(more)
        .setNextRoomSequence(events.last().roomSequence).build()

    @Test fun withdrawalProofExcludesOtherMutationsAndKeepsUnsubmittedDraft() = runBlocking<Unit> {
        val store = history()
        store.synchronize(room, 1) { page(accepted()) }
        val draft = SavedMessageEdit(message, 1, "保留")
        val edit = Mutation(id.user, room, message, 1, MessageChange.Edit(draft.text))
        val command = Mutation(id.user, room, message, 1, MessageChange.Withdraw)
        assertFalse(store.stageWithdrawal(command) { false })
        assertFalse(store.stageWithdrawal(command.copy(revision = 2)) { true })
        assertTrue(store.saveEdit(room, draft.copy(pending = edit)) { true })
        assertFalse(store.stageWithdrawal(command) { true })
        store.resolveEdit(edit, MutationResult.Rejected("closed"))
        assertTrue(store.stageWithdrawal(command) { true })
        assertFalse(store.stageWithdrawal(command.copy(operation = UUID.randomUUID())) { true })
        assertFalse(store.saveEdit(room, draft.copy(pending = edit)) { true })
        store.resolveWithdrawal(command, MutationResult.Pending)
        store.resolveWithdrawal(command.copy(operation = UUID.randomUUID()), MutationResult.Rejected("closed"))
        assertEquals(listOf(command), history().pendingWithdrawals(room))
        assertTrue(RoomHistory(context, id.copy(device = UUID.randomUUID())).pendingWithdrawals(room).isEmpty())
        store.resolveWithdrawal(command, MutationResult.Rejected("closed"))
        assertTrue(history().pendingWithdrawals(room).isEmpty())
        assertEquals(listOf(draft), history().savedEdits(room))
        val retry = command.copy(operation = UUID.randomUUID())
        assertTrue(store.stageWithdrawal(retry) { true })
        store.synchronize(room, 1) {
            page(event(2, RoomEventPayload.newBuilder().setMessageTombstone(
                RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                    .setMessageId(message.wireBytes()).setRoomSequence(2).setMessageRevision(2))))
        }
        assertTrue(store.pendingWithdrawals(room).isEmpty())
        assertTrue(store.savedEdits(room).isEmpty())
        assertFalse(store.stageWithdrawal(retry) { true })
        android.database.sqlite.SQLiteDatabase.openDatabase(historyFile(context.noBackupFilesDir, id).path, null, 0).use { db ->
            db.rawQuery("SELECT id FROM message_withdrawals", null).use { assertFalse(it.moveToFirst()) }
        }
    }

    @Test fun editProofSurvivesReopenButNotRevocation() = runBlocking<Unit> {
        val store = history()
        store.synchronize(room, 1) { page(accepted()) }
        val draft = SavedMessageEdit(message, 1, "  草稿  ")
        assertFalse(store.saveEdit(room, draft) { false })
        assertTrue(store.saveEdit(room, draft.copy(text = "初始消息")) { true })
        assertTrue(store.savedEdits(room).isEmpty())
        assertTrue(store.saveEdit(room, draft) { true })
        assertEquals(listOf(draft), history().savedEdits(room))
        assertTrue(RoomHistory(context, Identity(id.user, UUID.randomUUID())).savedEdits(room).isEmpty())
        assertTrue(RoomHistory(context, Identity(UUID.randomUUID(), id.device)).savedEdits(room).isEmpty())
        val command = Mutation(id.user, room, message, 1, MessageChange.Edit("草稿"))
        val staged = draft.copy(pending = command)
        assertTrue(store.saveEdit(room, staged) { true })
        assertFalse(store.saveEdit(room, draft) { true })
        store.discardEdit(room, message)
        store.resolveEdit(command.copy(operation = UUID.randomUUID()), MutationResult.Rejected("closed"))
        assertEquals(staged, history().savedEdits(room).single())
        store.synchronize(room, 1) { page(edit(2)) }
        store.resolveEdit(command, MutationResult.Rejected("closed"))
        assertEquals(draft, history().savedEdits(room).single())
        assertFalse(store.saveEdit(room, staged) { true })
        assertTrue(store.stageWithdrawal(Mutation(id.user, room, message, 2, MessageChange.Withdraw)) { true })
        val file = historyFile(context.noBackupFilesDir, id)
        android.database.sqlite.SQLiteDatabase.create(null).use { db ->
            val access = RoomAccess(db, file)
            access.attach()
            db.beginTransaction()
            try {
                access.begin()
                access.update(room.toString(), 2, false)
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
            db.rawQuery("SELECT id FROM history.message_edits", null).use { assertFalse(it.moveToFirst()) }
            db.rawQuery("SELECT id FROM history.message_withdrawals", null).use { assertFalse(it.moveToFirst()) }
        }
        assertFalse(store.saveEdit(room, draft) { true })
        assertTrue(history().savedEdits(room).isEmpty())
    }

    @Test fun schemaChangesReinstallSearchTriggersOnTheSameHistoryInstance() = runBlocking<Unit> {
        val store = history()
        store.synchronize(room, 1) { page(accepted()) }
        store.withSearch { assertEquals(1, search(SearchRequest("初始")).hits.size) }
        val file = historyFile(context.noBackupFilesDir, id)
        android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use {
            it.execSQL("DROP TRIGGER search_UPDATE")
        }
        store.synchronize(room, 1) { page(edit(2)) }
        store.withSearch {
            assertEquals(message.toString(), search(SearchRequest("新正文")).hits.single().document.id)
            assertTrue(search(SearchRequest("初始")).hits.isEmpty())
        }
    }

    @Test fun searchPagesExposeOnlyVisibleSourceRanges() = runBlocking {
        val source = accepted().payload.messageAccepted.toBuilder()
            .addEntities(TextSpan(0, 2, TextStyleKind.SPOILER).wire())
        val masked = event(1, RoomEventPayload.newBuilder().setMessageAccepted(source))
        history().synchronize(room, 1) { page(masked) }
        val hidden = history().searchPages("初始", null, HistoryFilter.TEXT).single().hits.single()
        assertEquals("[隐藏内容]", hidden.text)
        assertTrue(hidden.matches.isEmpty())
        history().synchronize(room, 2) { page(edit(2)) }
        val visible = history().searchPages("正文", room, HistoryFilter.TEXT).single().hits.single()
        assertEquals("新正文", visible.text)
        assertEquals(listOf(com.composeim.search.TextRange(1, 2)), visible.matches)
    }

    @Test fun replayRestoresMissingAttributionWithoutReplacingEditsOrTombstones() = runBlocking {
        val prior = accepted()
        history().synchronize(room, 2) { page(prior, edit(2)) }
        val source = UUID.randomUUID()
        val enriched = prior.toBuilder().setPayload(prior.payload.toBuilder().setMessageAccepted(
            prior.payload.messageAccepted.toBuilder().setTimelineSequence(8).setMentionsEveryone(true)
                .setForwardedFromMessageId(source.wireBytes()).setForwardedFromUserId(id.user.wireBytes()))).build()
        repeat(2) { history().applyTail(room, tail(1, 1, enriched), 0, 1) }
        val restored = history().messages(room).single()
        assertEquals(8L, restored.timelineSequence)
        assertEquals("新正文", restored.text)
        assertEquals(ForwardedFrom(source, id.user), restored.forwardedFrom)
        assertEquals(listOf(MentionTarget.Everyone), restored.mentions)
        val withdrawn = event(3, RoomEventPayload.newBuilder().setMessageTombstone(
            RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                .setMessageId(message.wireBytes()).setRoomSequence(3).setMessageRevision(3)))
        history().applyTail(room, tail(3, 3, withdrawn), 0, 1)
        history().applyTail(room, tail(1, 1, enriched), 0, 1)
        val row = history().messages(room).single()
        assertTrue(row.withdrawn && row.mentions.isEmpty() && row.forwardedFrom == null)
    }

    @Test fun retainMentionAndForwardMetadataUntilWithdrawal() = runBlocking {
        val user = UUID.randomUUID()
        val original = UUID.randomUUID()
        val payload = accepted().payload.messageAccepted.toBuilder()
            .addMentionUserIds(user.wireBytes()).setMentionsEveryone(true)
            .setForwardedFromMessageId(original.wireBytes())
        suspend fun receive() {
            history().synchronize(room, 2) {
                page(event(1, RoomEventPayload.newBuilder().setMessageAccepted(payload)), edit(2))
            }
        }
        assertTrue(runCatching { receive() }.exceptionOrNull() is InvalidFrame)
        payload.setForwardedFromUserId(user.wireBytes()).addMentionUserIds(user.wireBytes())
        assertTrue(runCatching { receive() }.isFailure)
        assertTrue(history().messages(room).isEmpty())
        payload.clearMentionUserIds().addMentionUserIds(user.wireBytes())
        receive()
        val row = history().messages(room).single()
        assertEquals("新正文", row.text)
        assertEquals(ForwardedFrom(original, user), row.forwardedFrom)
        assertEquals(listOf(MentionTarget.User(user), MentionTarget.Everyone), row.mentions)
        history().synchronize(room, 1) {
            page(event(3, RoomEventPayload.newBuilder().setMessageTombstone(
                RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                    .setMessageId(message.wireBytes()).setRoomSequence(3).setMessageRevision(3))))
        }
        val removed = history().messages(room).single()
        assertTrue(removed.withdrawn && removed.mentions.isEmpty() && removed.forwardedFrom == null)
    }

    @Test fun interruptedReplacementResumesAcrossBatchBoundary() = runBlocking {
        val ids = List(101) { UUID.randomUUID() }
        val events = ids.mapIndexed { i, key ->
            val seq = i + 1L
            event(seq, RoomEventPayload.newBuilder().setMessageAccepted(
                accepted().payload.messageAccepted.toBuilder().setRoomSequence(seq).setMessageId(key.wireBytes())))
        }
        history().synchronize(room, events.size) { page(*events.toTypedArray()) }
        val request = SearchRequest("初始", pageSize = 150)
        history().withSearch { assertEquals(101, search(request).hits.size) }
        deleteTestIndex(context, id)
        val file = context.noBackupFilesDir.resolve("rooms-${id.user}-${id.device}.sqlite")
        fun open() = android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0)
        open().use {
            it.execSQL("""CREATE TRIGGER interrupt_import BEFORE DELETE ON search_pending
                WHEN (SELECT count(*) FROM search_pending)=1
                BEGIN SELECT RAISE(ABORT,'interrupt import'); END""")
        }
        val failure = runCatching { history().withSearch { search(request) } }.exceptionOrNull()
        assertTrue(failure is android.database.sqlite.SQLiteException && failure.message.orEmpty().contains("interrupt import"))
        open().use { db ->
            db.execSQL("DROP TRIGGER interrupt_import")
            db.rawQuery("SELECT count(*) FROM search_pending", null).use {
                assertTrue(it.moveToFirst())
                assertEquals(1, it.getInt(0))
            }
        }
        history().withSearch {
            val rows = search(request).hits
            assertEquals(ids.size, rows.size)
            assertEquals(ids.toSet(), rows.map { UUID.fromString(it.document.id) }.toSet())
        }
    }

    @Test fun partialOrDamagedIndexReplaysFromHistory() = runBlocking {
        history().synchronize(room, 2) { page(accepted(), edit(2)) }
        suspend fun verify() {
            history().withSearch {
                assertEquals(message.toString(), search(SearchRequest("新正文")).hits.single().document.id)
                assertTrue(search(SearchRequest("初始")).hits.isEmpty())
            }
            assertEquals("新正文", history().messages(room).single().text)
        }
        verify()
        val file = testIndex(context, id)
        for (table in listOf("documents", "fields")) {
            android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use {
                it.execSQL("DROP TABLE $table")
            }
            verify()
        }
        file.writeText("damaged index file")
        verify()
    }

    @Test fun missingIndexRestoresCurrentRevisionsOnly() = runBlocking {
        history().synchronize(room, 2) { page(accepted(), edit(2)) }
        val query = SearchRequest("新正文")
        history().withSearch { assertEquals(1, search(query).hits.size) }
        deleteTestIndex(context, id)
        // Opening and closing the empty replacement must not consume the recovery signal.
        history().withSearch { }
        history().withSearch {
            assertEquals(message.toString(), search(query).hits.single().document.id)
            assertTrue(search(SearchRequest("初始")).hits.isEmpty())
        }
        RoomHistory(context, id.copy(device = UUID.randomUUID())).withSearch {
            assertTrue(search(query).hits.isEmpty())
        }
        history().synchronize(room, 1) {
            page(event(3, RoomEventPayload.newBuilder().setMessageTombstone(
                RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                    .setMessageId(message.wireBytes()).setRoomSequence(3).setMessageRevision(3))))
        }
        history().withSearch { assertTrue(search(query).hits.isEmpty()) }
        deleteTestIndex(context, id)
        history().withSearch { assertTrue(search(query).hits.isEmpty()) }
        assertTrue(history().messages(room).single().withdrawn)
    }

    @Test fun rollbackAndResumeWithEditAndWithdrawal() = runBlocking {
        val failure = runCatching { history().synchronize(room, 2) { page(accepted(), edit(2, UUID.randomUUID())) } }
        assertTrue(failure.exceptionOrNull() is InvalidFrame)
        assertTrue(history().messages(room).isEmpty())
        val cursor = history().synchronize(room, 1) {
            when (it.afterRoomSequence) {
                0L -> page(accepted(), more = true)
                1L -> page(edit(2))
                else -> error("Unexpected cursor")
            }
        }
        assertEquals(2L, cursor)
        assertEquals("新正文", history().messages(room).single().text)
        assertTrue(history().messages(room, before = 1).isEmpty())
        assertTrue(RoomHistory(context, id.copy(user = UUID.randomUUID())).messages(room).isEmpty())
        history().withSearch {
            assertTrue(search(SearchRequest("初始")).hits.isEmpty())
            assertEquals(message.toString(), search(SearchRequest("新正文")).hits.single().document.id)
            rebuild()
            assertEquals(1, search(SearchRequest("新正文", group = room.toString())).hits.size)
        }
        val tombstone = event(3, RoomEventPayload.newBuilder().setMessageTombstone(
            RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                .setMessageId(message.wireBytes()).setRoomSequence(3).setMessageRevision(3)))
        history().synchronize(room, 2) {
            assertEquals(2L, it.afterRoomSequence)
            page(tombstone, edit(4))
        }
        val row = history().messages(room).single()
        history().withSearch { assertTrue(search(SearchRequest("新正文")).hits.isEmpty()) }
        assertTrue(row.withdrawn)
        assertEquals("", row.text)
        assertEquals(3L, row.revision)
    }

    private fun tail(lo: Long, hi: Long, vararg events: GroupEvent, trimmed: Long = 0) =
        GroupEventTailPage.newBuilder().setRoomId(room.wireBytes()).setOldestReturnedSequence(lo)
            .setNewestReturnedSequence(hi).setHeadRoomSequence(8).setHasOlder(lo > trimmed + 1)
            .setLogTrimmedThroughRoomSequence(trimmed).addAllEvents(events.toList()).build()

    @Test fun rosterRevisionTracksOtherMembersAndRollsBackInvalidPages() = runBlocking {
        val other = UUID.randomUUID()
        fun role(seq: Long, revision: Long, value: Int = 2) =
            event(seq, RoomEventPayload.newBuilder().setMemberRoleChanged(
                RoomMemberRoleChangedPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(seq)
                    .setTargetUserId(other.wireBytes()).setRoleValue(value).setMembershipRevision(revision)))
        val transfer = event(5, RoomEventPayload.newBuilder().setOwnershipTransferred(
            GroupOwnershipTransferredPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(5)
                .setOwnerUserId(id.user.wireBytes()).setPreviousOwnerUserId(other.wireBytes()).setMembershipRevision(4)))
        val leave = event(8, RoomEventPayload.newBuilder().setMembershipChanged(
            GroupMembershipChangedPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(8)
                .setTargetUserId(other.wireBytes()).setActionValue(2).setMembershipRevision(6)))
        history().applyTail(room, tail(5, 5, transfer), 6, 1)
        assertEquals(4L, history().board(room).membershipRevision)
        for (invalid in listOf(role(8, 6, 1), role(8, 0))) {
            val failure = runCatching {
                history().applyTail(room, tail(7, 8, role(7, 5), invalid), 0, 2)
            }.exceptionOrNull()
            assertTrue(failure is InvalidFrame)
            assertEquals(4L, history().board(room).membershipRevision)
        }
        history().applyTail(room, tail(7, 7, role(7, 5)), 8, 1)
        assertEquals(5L, history().board(room).membershipRevision)
        repeat(2) { history().applyTail(room, tail(8, 8, leave), 0, 1) }
        history().applyTail(room, tail(5, 5, transfer), 6, 1)
        assertEquals(6L, history().board(room).membershipRevision)
        assertEquals(0L, history().board(room).policyRevision)
        assertEquals(0L, history().board(UUID.randomUUID()).membershipRevision)
    }

    @Test fun groupSendingSurvivesRestartAndRejectsObsoleteDecisions() = runBlocking {
        membership(1, true)
        val row = Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1),
            ConversationStatus.Ready(1, 0, 0, 0, 0, null), ConversationDetails())
        suspend fun read(source: RoomHistory = history(), item: Conversation = row) =
            source.withRoomControls(listOf(item)).single().details
        assertTrue(read().allowsSending)
        assertTrue(history().recordGroupSending(room, 1, 2, true))
        val denied = read()
        assertTrue(denied.groupRoleRestricted)
        assertFalse(denied.allowsSending)
        assertTrue(read(RoomHistory(context, Identity(id.user, UUID.randomUUID()))).allowsSending)
        assertTrue(read(item = row.copy(entry = row.entry.copy(room = UUID.randomUUID()))).allowsSending)
        assertFalse(history().recordGroupSending(room, 1, 2, false))
        assertFalse(history().recordGroupSending(room, 1, 1, false))
        assertFalse(read().allowsSending)
        assertTrue(history().recordGroupSending(room, 1, 3, false))
        assertFalse(history().recordGroupSending(room, 1, 2, true))
        assertTrue(read(item = row.copy(details = denied)).allowsSending)
        assertTrue(history().recordGroupSending(room, 1, 4, true))
        membership(2, false)
        assertFalse(history().recordGroupSending(room, 1, 5, true))
        assertFalse(read().groupRoleRestricted)
        membership(3, true)
        assertFalse(history().recordGroupSending(room, 1, 6, true))
        assertTrue(read().allowsSending)
        assertTrue(history().recordGroupSending(room, 3, 6, false))
    }

    @Test fun roomFreezeTracksLatestSequenceAcrossReplayAndRemoval() = runBlocking {
        membership(1, true)
        val actor = UUID.randomUUID()
        fun control(seq: Long, frozen: Boolean, stamp: Long = 1000) =
            event(seq, RoomEventPayload.newBuilder().setRoomFreezeChanged(
                RoomFreezeChangedPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(seq)
                    .setActorUserId(actor.wireBytes()).setIsFrozen(frozen).setServerCreatedAtMs(stamp)))
        val row = Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1), ConversationStatus.Ready(
            2, 0, 0, 0, 0, null), ConversationDetails())
        suspend fun details(item: Conversation = row) = history().withRoomControls(listOf(item)).single().details
        val freeze = control(2, true)
        repeat(2) { history().applyTail(room, tail(2, 2, freeze), 3, 1) }
        assertTrue(details().roomFrozen)
        assertFalse(details().allowsSending)
        assertTrue(details(row.copy(entry = row.entry.copy(room = UUID.randomUUID()))).allowsSending)
        val failure = runCatching {
            history().applyTail(room, tail(3, 4, control(3, false), control(4, false, -1)), 0, 2)
        }.exceptionOrNull()
        assertTrue(failure is InvalidFrame)
        assertFalse(details().allowsSending)
        history().applyTail(room, tail(5, 5, control(5, false)), 6, 1)
        history().applyTail(room, tail(2, 2, freeze), 3, 1)
        assertTrue(details().allowsSending)
        assertFalse(details(row.copy(details = ConversationDetails(directCanSend = false))).allowsSending)
        history().applyTail(room, tail(6, 6, control(6, true)), 0, 1)
        assertTrue(details().roomFrozen)
        membership(2, false)
        assertFalse(details().roomFrozen)
    }

    @Test fun ownMuteIsScopedMonotonicAndPurgedOnRemoval() = runBlocking {
        membership(1, true)
        val actor = UUID.randomUUID()
        val now = System.currentTimeMillis()
        fun mute(seq: Long, target: UUID, until: Long) = event(seq, RoomEventPayload.newBuilder().setMemberMuted(
            RoomMemberMutedPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(seq)
                .setActorUserId(actor.wireBytes()).setTargetUserId(target.wireBytes())
                .setServerCreatedAtMs(now).setMuteUntilMs(until)))
        val extended = mute(6, id.user, now + 60000)
        repeat(2) { history().applyTail(room, tail(6, 6, extended), 7, 1) }
        history().applyTail(room, tail(2, 2, mute(2, id.user, now + 30000)), 3, 1)
        history().applyTail(room, tail(7, 7, mute(7, UUID.randomUUID(), now + 90000)), 8, 1)
        assertEquals(now + 60000, history().board(room).memberMuteUntilMillis)
        assertEquals(0L, history().board(UUID.randomUUID()).memberMuteUntilMillis)
        val failure = runCatching {
            history().applyTail(room, tail(8, 9, mute(8, id.user, now + 120000), mute(9, id.user, now)), 0, 2)
        }.exceptionOrNull()
        assertTrue(failure is InvalidFrame)
        assertEquals(now + 60000, history().board(room).memberMuteUntilMillis)
        membership(2, false)
        assertEquals(0L, history().board(room).memberMuteUntilMillis)
    }

    @Test fun policyRevisionSurvivesReplayAndRejectsMalformedUpdates() = runBlocking {
        fun update(seq: Long, revision: Long, role: Int = 3, permissions: List<Int> = listOf(1)) =
            event(seq, RoomEventPayload.newBuilder().setRolePermissionsChanged(
                RoomRolePermissionsChangedPayload.newBuilder().setRoomId(room.wireBytes())
                    .setRoomSequence(seq).setRevision(revision).setRoleValue(role)
                    .addAllPermissionsValue(permissions)))
        val revoke = update(6, 5)
        history().applyTail(room, tail(6, 6, revoke), 7, 1)
        history().applyTail(room, tail(6, 6, revoke), 7, 1)
        history().applyTail(room, tail(2, 2, update(2, 4, permissions = listOf(1, 5, 6))), 3, 1)
        assertEquals(5L, history().board(room).policyRevision)
        assertEquals(0L, history().board(UUID.randomUUID()).policyRevision)
        for (invalid in listOf(update(8, 7, role = 1), update(8, 7, permissions = listOf(1, 1)),
            update(8, 7, permissions = listOf(9)), update(8, 0))) {
            val failure = runCatching {
                history().applyTail(room, tail(7, 8, update(7, 6), invalid), 0, 2)
            }.exceptionOrNull()
            assertTrue(failure is InvalidFrame)
            assertEquals(5L, history().board(room).policyRevision)
        }
        history().applyTail(room, tail(7, 8, update(7, 6, permissions = emptyList())), 0, 2)
        assertEquals(6L, history().board(room).policyRevision)
    }

    @Test fun latePagesCannotRestoreClearedAnnouncementsOrUnpinnedMessages() = runBlocking {
        fun pin(seq: Long, pinned: Boolean) = event(seq, RoomEventPayload.newBuilder().setPinnedMessageChanged(
            RoomPinnedMessageChangedPayload.newBuilder().setRoomId(room.wireBytes()).setMessageId(message.wireBytes())
                .setRoomSequence(seq).setIsPinned(pinned)))
        fun announce(seq: Long, revision: Long, text: String) = event(seq, RoomEventPayload.newBuilder().setAnnouncementChanged(
            RoomAnnouncementChangedPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(seq)
                .setRevision(revision).setBody(text)))
        history().applyTail(room, tail(6, 8, pin(6, false), announce(8, 2, "")), 0, 3)
        history().applyTail(room, tail(1, 3, accepted(), pin(2, true), announce(3, 1, "旧公告")), 4, 3)
        assertEquals(GroupBoard("", 2), history().board(room))
    }

    private suspend fun membership(sequence: Long, granted: Boolean, onCommit: () -> Unit = {}, beforeAck: suspend () -> Unit = {}) {
        val member = GroupMembershipChangedPayload.newBuilder().setRoomId(room.wireBytes())
            .setTargetUserId(id.user.wireBytes()).setActionValue(if (granted) 1 else 2).setMembershipRevision(sequence)
        if (granted) member.title = "测试群"
        val change = SyncRecord.newBuilder().setUserSyncSequence(sequence).setSourceEventId(UUID.randomUUID().wireBytes())
            .setPayload(PersonalSyncPayload.newBuilder().setMembershipChanged(member))
        PersonalSync(context.noBackupFilesDir, id, onCommit).synchronize(Exchange { request, _, _ ->
            if (request.hasSyncPull()) Envelope.newBuilder().setSyncBatch(SyncBatch.newBuilder().setGeneration(1)
                .setCapabilityProfile("base").setNextSyncToken("next$sequence").setSyncReceipt("receipt$sequence")
                .addRecords(change)).build()
            else {
                check(request.hasSyncAck())
                beforeAck()
                Envelope.newBuilder().setAcknowledged(Acknowledged.getDefaultInstance()).build()
            }
        })
    }

    @Test fun workerIndexesCommitsRecoversOnRestartAndEvictsWithoutForegroundQueries() = runBlocking<Unit> {
        membership(1, true)
        val first = history()
        val worker = launch { first.maintainSearchIndex() }
        try {
            first.synchronize(room, 10) { page(accepted()) }
            awaitIndex(context, id, "初始", 1)
        } finally { worker.cancelAndJoin() }
        first.synchronize(room, 10) { page(edit(2)) }
        val restored = history()
        val resumed = launch { restored.maintainSearchIndex() }
        try {
            awaitIndex(context, id, "新正文", 1)
            awaitIndex(context, id, "初始", 0)
            val next = edit(3).payload.messageEdited.toBuilder().setText("再次修改")
            restored.synchronize(room, 10) { page(event(3, RoomEventPayload.newBuilder().setMessageEdited(next))) }
            awaitIndex(context, id, "再次修改", 1)
            val other = Identity(id.user, UUID.randomUUID())
            val independent = RoomHistory(context, other)
            independent.synchronize(room, 10) { page(accepted()) }
            assertEquals(1, independent.withSearch { search(SearchRequest("初始")) }.hits.size)
            awaitIndex(context, other, "再次修改", 0)
            membership(2, false, restored::requestIndexUpdate) {
                awaitIndex(context, id, "再次修改", 0)
            }
            awaitIndex(context, other, "初始", 1)
        } finally { resumed.cancelAndJoin() }
    }

    @Test fun revocationPurgesBeforeAckAndFencesOldPagesAfterRejoin() = runBlocking {
        membership(1, true)
        val pin = event(2, RoomEventPayload.newBuilder().setPinnedMessageChanged(RoomPinnedMessageChangedPayload.newBuilder()
            .setRoomId(room.wireBytes()).setRoomSequence(2).setMessageId(message.wireBytes()).setIsPinned(true)))
        val announcement = event(3, RoomEventPayload.newBuilder().setAnnouncementChanged(RoomAnnouncementChangedPayload.newBuilder()
            .setRoomId(room.wireBytes()).setRoomSequence(3).setRevision(1).setBody("旧公告")))
        history().synchronize(room, 10) { page(accepted(), pin, announcement) }
        val request = SearchRequest("初始消息")
        assertEquals(setOf(message), history().board(room).pinned)
        assertEquals(1, history().withSearch { search(request) }.hits.size)
        val late = runCatching {
            history().synchronize(room, 10) {
                membership(2, false) {
                    assertTrue(history().messages(room).isEmpty())
                    assertEquals(GroupBoard(), history().board(room))
                }
                membership(3, true)
                page(edit(4))
            }
        }
        assertTrue(late.exceptionOrNull() is com.composeim.protocol.InvalidFrame)
        assertEquals(0L, history().coverage(room).through)
        assertTrue(runCatching { history().applyTail(room, tail(1, 1, accepted()), 0, 1, grant = 1) }.isFailure)
        assertTrue(history().withSearch { search(request) }.hits.isEmpty())
        com.composeim.search.SearchIndex.open(context, "rooms-${id.user}-${id.device}", com.composeim.search.TextMode.COMPATIBILITY_CASE_INSENSITIVE).use {
            assertTrue(it.search(request).hits.isEmpty())
        }
        history().synchronize(room, 10) { page(accepted()) }
        assertEquals(1, history().withSearch { search(request) }.hits.size)
    }

    @Test fun quotaIsDurableScopedAndProtectsActiveReaders() = runBlocking<Unit> {
        val quota = CacheQuota(64_000_000)
        assertTrue(runCatching { CacheQuota(63_999_999) }.isFailure)
        assertTrue(runCatching { CacheQuota(50_000_000_001) }.isFailure)
        val busy = CacheCharge("busy", 50_000_000, 1, busy = true)
        val recent = CacheCharge("new", 10_000_000, 6)
        val older = CacheCharge("old", 10_000_000, 4)
        val equal = CacheCharge("equal", 4_000_000, 4)
        assertEquals(setOf("equal", "old"), quota.evictions(listOf(recent, older, busy, equal), null))
        assertEquals(setOf("old"), quota.evictions(listOf(recent, older, busy), null))
        assertEquals(setOf("old"), quota.evictions(listOf(recent, older), 4))
        assertEquals(emptySet<String>(), quota.evictions(listOf(busy, recent), null))
        assertEquals(setOf("new"), quota.evictions(listOf(busy, recent), Long.MAX_VALUE))
        assertEquals(CacheQuota(), history().reviewCache().quota)
        assertEquals(quota, history().reviewCache(update = quota).quota)
        assertEquals(quota, history().reviewCache().quota)
        assertEquals(CacheQuota(), RoomHistory(context, id.copy(device = UUID.randomUUID())).reviewCache().quota)
        assertEquals(CacheQuota(50_000_000_000), history().reviewCache(update = CacheQuota(50_000_000_000)).quota)
    }

    @Test fun retainedOriginalRequiresFreshAuthorizationAndMatchingDigest() = runBlocking<Unit> {
        val media = UUID.randomUUID()
        val root = transferDirectory(context.noBackupFilesDir, id)
        val original = LocalOriginals(root).file(room, message, media)
        val data = "test-data".encodeToByteArray()
        val sha = java.security.MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }
        var allowed = true
        var plans = 0
        var transfers = 0
        val resources = Resources(id, root, { allowed }, { _, _ ->
            plans++
            check(allowed)
            org.json.JSONObject().put("plan", org.json.JSONObject().put("mode", "http_get")
                .put("expectedByteCount", data.size).put("expiresAtUnixMilliseconds", Long.MAX_VALUE)
                .put("checksum", org.json.JSONObject().put("algorithm", "sha256").put("value", sha)))
        }, { _, _ -> transfers++; data })
        val db = history()
        val messageWithMedia = accepted().payload.messageAccepted.toBuilder().addMediaIds(media.wireBytes())
        db.synchronize(room, 10) { page(event(1, RoomEventPayload.newBuilder().setMessageAccepted(messageWithMedia))) }
        db.saveDirectory(listOf(Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1),
            ConversationStatus.Ready(1, 0, 0, 0, 1, null), ConversationDetails())))
        val item = db.files().entries.single()
        try {
            val candidate = item.copy(info = item.info.copy(size = data.size.toLong()))
            assertTrue(runCatching { db.cacheOriginal(candidate.copy(info = item.info.copy(size = 1)), resources) }.isFailure)
            assertEquals(0, transfers)
            db.cacheOriginal(candidate, resources)
            assertTrue(history().files().entries.single().cached)
            assertTrue(db.files(FileQuery(retainedOnly = true)).entries.isEmpty())
            assertEquals(data.size.toLong(), db.originalUsage(0).cached)
            val older = CacheCharge("sticker", 64_000_000, 1)
            val review = db.reviewCache(listOf(older), update = CacheQuota(64_000_000))
            assertEquals(setOf("sticker"), review.removeExternal)
            assertTrue(original.exists())
            val newer = older.copy(lastUsed = Long.MAX_VALUE)
            val sink = java.io.ByteArrayOutputStream()
            resources.downloadTo(room, message, media) {
                assertFalse(runBlocking { history().removeCachedOriginal(item) })
                val inUse = runBlocking { history().reviewCache(listOf(newer), clearBefore = Long.MAX_VALUE) }
                assertEquals(data.size.toLong(), inUse.originals.cached)
                assertEquals(setOf("sticker"), inUse.removeExternal)
                assertTrue(original.exists())
                sink
            }
            assertArrayEquals(data, sink.toByteArray())
            val trimmed = db.reviewCache(listOf(newer))
            assertTrue(trimmed.removeExternal.isEmpty())
            assertEquals(data.size.toLong(), trimmed.originals.removed)
            assertFalse(original.exists())
            assertTrue(history().files().entries.single().automaticAttempted)
            db.retain(item, resources)
            assertEquals(data.size.toLong(), db.originalUsage(Long.MAX_VALUE).retained)
            assertTrue(db.reviewCache(listOf(newer)).removeExternal.isEmpty())
            assertTrue(history().files(FileQuery(retainedOnly = true)).entries.single().retained)
            suspend fun download(): ByteArray {
                val output = java.io.ByteArrayOutputStream()
                resources.downloadTo(room, message, media) { output }
                return output.toByteArray()
            }
            assertArrayEquals(data, download())
            assertEquals(2, transfers)
            allowed = false
            var opened = false
            assertTrue(runCatching { resources.downloadTo(room, message, media) {
                opened = true
                java.io.ByteArrayOutputStream()
            } }.isFailure)
            assertFalse(opened)
            allowed = true
            original.writeBytes(ByteArray(data.size))
            assertArrayEquals(data, download())
            assertEquals(3, transfers)
            assertEquals(7, plans)
            assertFalse(db.removeCachedOriginal(item))
            db.setOriginalRetained(item, false)
            assertTrue(history().files().entries.single().cached)
            assertEquals(data.size.toLong(), db.originalUsage().cached)
            assertTrue(original.isFile)
            val stale = db.files().entries.single()
            allowed = false
            history().setOriginalRetained(stale, true)
            assertFalse(db.removeCachedOriginal(stale))
            assertEquals(data.size.toLong(), db.originalUsage(Long.MAX_VALUE).retained)
            db.setOriginalRetained(item, false)
            assertEquals(7, plans)
            assertTrue(history().removeCachedOriginal(stale))
            assertFalse(original.exists())
            assertFalse(db.removeCachedOriginal(stale))
            assertTrue(runCatching { db.setOriginalRetained(stale, true) }.isFailure)
            val cleared = history().files().entries.single()
            assertTrue(cleared.automaticAttempted && !cleared.cached && !cleared.retained)
            allowed = true
            db.downloadOriginal(cleared, resources)
            assertArrayEquals(data, original.readBytes())
            assertTrue(history().files().entries.single().cached)
            db.saveDirectory(emptyList())
            assertTrue(runCatching { db.setOriginalRetained(item, true) }.isFailure)
            assertTrue(runCatching { db.retain(item, resources) }.isFailure)
            assertTrue(db.removeCachedOriginal(item))
            assertFalse(original.exists())
        } finally { root.deleteRecursively() }
    }

    private val image = UUID.randomUUID()
    private fun remotePage(seq: Long = 1, ordinal: Int = 0, media: UUID = image, upper: Long = 10,
        next: String? = null, source: UUID = room, name: String = "相册.jpg"): JSONObject {
        fun key(id: UUID) = JSONObject().put("rawValue", id.toString().uppercase())
        val home = JSONObject().put("room", JSONObject().put("_0", key(source)))
        val descriptor = JSONObject().put("revision", 1).put("contentType", "image/jpeg").put("state", "ready")
            .put("key", JSONObject().put("home", home).put("mediaID", key(media)))
            .put("checksum", JSONObject().put("algorithm", "sha256").put("value", "a".repeat(64)))
            .put("byteCount", 400).put("displayName", name)
        val position = JSONObject().put("roomSequence", seq).put("ordinal", ordinal).put("mediaID", key(media))
        val item = JSONObject().put("messageID", key(message)).put("messageRevision", 1).put("createdAt", 100)
            .put("position", position).put("descriptor", descriptor)
        return JSONObject().put("items", JSONArray().put(item)).put("snapshotUpperRoomSequence", upper).put("nextCursor", next)
    }

    private fun remoteFiles(response: suspend (JSONObject) -> JSONObject) =
        Resources(id, transferDirectory(context.noBackupFilesDir, id), { true }, { path, body ->
            assertEquals("/api/rooms/${room.toString().uppercase()}/resources/query", path)
            response(checkNotNull(body))
        }, { _, _ -> error("No payload download during a directory scan") })

    private fun readyForFiles() = Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1),
        ConversationStatus.Ready(10, 0, 0, 0, 1, null), ConversationDetails())

    @Test fun remotePagesResumeAndMergeWithoutMovingHistory() = runBlocking<Unit> {
        val db = history()
        db.saveDirectory(listOf(readyForFiles()))
        val query = RoomFileQuery(room, FileCategory.IMAGE, 101, 99, 1)
        val second = UUID.randomUUID()
        val result = db.syncFiles(remoteFiles {
            assertEquals("image", it.getString("category"))
            assertEquals(101L, it.getLong("before"))
            assertEquals(99L, it.getLong("after"))
            assertFalse(it.has("cursor"))
            remotePage(ordinal = 1, media = second, next = "page-2")
        }, query)
        assertEquals(RoomFileProgress.MORE, result)
        assertEquals(RoomFileProgress.MORE, history().fileProgress(query))
        assertTrue(db.messages(room).isEmpty())
        assertEquals(0L, db.coverage(room).through)
        for (bad in listOf(remotePage(upper = 11), remotePage(next = "page-2"),
            remotePage(ordinal = 1), remotePage(source = UUID.randomUUID()), remotePage(seq = 11))) {
            assertTrue(runCatching { db.syncFiles(remoteFiles { bad }, query) }.isFailure)
            assertEquals(second, db.files().entries.single().media)
        }
        assertEquals(RoomFileProgress.COMPLETE, history().syncFiles(remoteFiles {
            assertEquals("page-2", it.getString("cursor"))
            remotePage(name = "path/远端.jpg")
        }, query))
        val one = db.files(limit = 1)
        assertEquals(image, one.entries.single().media)
        assertEquals(second, db.files(after = checkNotNull(one.next)).entries.single().media)
        assertEquals("远端.jpg", db.files(FileQuery(name = "远端")).entries.single().info.name)
        val payload = accepted().payload.messageAccepted.toBuilder().addMediaIds(image.wireBytes()).addMediaIds(second.wireBytes())
        db.synchronize(room, 10) { page(event(1, RoomEventPayload.newBuilder().setMessageAccepted(payload))) }
        assertEquals(listOf(image, second), db.files().entries.map { it.media })
        assertEquals("远端.jpg", db.files(FileQuery(name = "远端")).entries.single().info.name)
        assertEquals(1L, db.coverage(room).through)
    }

    @Test fun refreshedDirectoryEvictsOnlyMissingBindingsInsideItsRange() = runBlocking<Unit> {
        val db = history()
        db.saveDirectory(listOf(readyForFiles()))
        val all = RoomFileQuery(room, limit = 1)
        val second = UUID.randomUUID()
        val empty = remoteFiles { JSONObject().put("snapshotUpperRoomSequence", 10).put("items", JSONArray()) }
        db.syncFiles(remoteFiles { remotePage(ordinal = 1, media = second, next = "two") }, all)
        db.syncFiles(remoteFiles { remotePage() }, all)
        db.syncFiles(empty, RoomFileQuery(room, FileCategory.VIDEO))
        db.syncFiles(empty, RoomFileQuery(room, before = 100))
        assertEquals(2, db.files().entries.size)
        db.syncFiles(remoteFiles { remotePage(ordinal = 1, media = second, next = "again") }, all)
        assertEquals(2, db.files().entries.size)
        db.syncFiles(empty, all)
        assertEquals(second, db.files().entries.single().media)
        db.syncFiles(empty, RoomFileQuery(room, FileCategory.IMAGE))
        assertTrue(db.files().entries.isEmpty())
    }

    @Test fun remoteDirectoryDenialTombstoneAndLateResponseCannotRestoreFiles() = runBlocking<Unit> {
        val db = history()
        db.saveDirectory(listOf(readyForFiles()))
        val query = RoomFileQuery(room)
        val start = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val pending = async {
            runCatching { db.syncFiles(remoteFiles { start.complete(Unit); release.await(); remotePage() }, query) }
        }
        start.await()
        db.syncFiles(remoteFiles { remotePage() }, query)
        assertEquals(1, db.files().entries.size)
        val denied = db.syncFiles(remoteFiles { throw AccountFailure(404, null, null) }, RoomFileQuery(room, FileCategory.IMAGE))
        assertEquals(RoomFileProgress.DENIED, denied)
        release.complete(Unit)
        assertTrue(pending.await().isFailure)
        assertTrue(db.files().entries.isEmpty())
        assertEquals(RoomFileProgress.DENIED, history().fileProgress(query))
        db.syncFiles(remoteFiles { remotePage() }, query)
        assertEquals(1, db.files().entries.size)
        val removed = event(2, RoomEventPayload.newBuilder().setMessageTombstone(
            RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                .setMessageId(message.wireBytes()).setRoomSequence(2).setMessageRevision(2)))
        db.synchronize(room, 10) { page(removed) }
        assertTrue(db.files().entries.isEmpty())
        db.syncFiles(remoteFiles { remotePage() }, query)
        assertTrue(db.files().entries.isEmpty())
        assertTrue(runCatching {
            db.syncFiles(remoteFiles { db.saveDirectory(emptyList()); remotePage() }, query)
        }.isFailure)
    }

    @Test fun fileDirectorySplitsMessagesFiltersNamesAndHonorsAccessChanges() = runBlocking<Unit> {
        val db = history()
        val other = UUID.randomUUID()
        val first = maxOf(room, other, compareBy { it.toString() })
        val last = if (first == room) other else room
        fun ready(key: UUID) = Conversation(DirectoryEntry(key, ConversationKind.GROUP, 1, 1),
            ConversationStatus.Ready(1, 0, 0, 0, 1, null), ConversationDetails())
        val ids = listOf(first, last).associateWith { List(3) { UUID.randomUUID() } }
        for ((key, media) in ids) {
            val payload = accepted().payload.messageAccepted.toBuilder().setRoomId(key.wireBytes()).setText("不按正文匹配")
            for ((n, asset) in media.withIndex()) {
                val kind = listOf(MediaKind.MEDIA_KIND_ANIMATED_IMAGE, MediaKind.MEDIA_KIND_FILE, MediaKind.MEDIA_KIND_VIDEO)[n]
                val hint = MediaPresentation.newBuilder().setMediaId(asset.wireBytes()).setKind(kind)
                    .setContentType("application/octet-stream").setByteCount(10)
                    .setResourceDescriptor(RoomResourceDescriptor.newBuilder().setMediaId(asset.wireBytes())
                        .setByteCount(10).setContentType("application/octet-stream").setDisplayName("ＩＭ-$n"))
                payload.addMediaIds(asset.wireBytes()).addMediaPresentations(hint)
            }
            db.synchronize(key, 10) { page(event(1, RoomEventPayload.newBuilder().setMessageAccepted(payload)))
                .toBuilder().setRoomId(key.wireBytes()).build() }
        }
        assertTrue(db.files().entries.isEmpty())
        db.saveDirectory(listOf(ready(first), ready(last)))
        val a = db.files(limit = 2)
        val b = history().files(after = checkNotNull(a.next), limit = 2)
        val c = db.files(after = checkNotNull(b.next), limit = 2)
        assertNull(c.next)
        val saved = FileCursor.savePath(listOf(checkNotNull(a.next), checkNotNull(b.next)))
        val restored = checkNotNull(FileCursor.restorePath(saved, id, FileQuery()))
        assertEquals(b.entries, history().files(after = restored.first(), limit = 2).entries)
        assertEquals(c.entries, history().files(after = restored.last(), limit = 2).entries)
        assertNull(FileCursor.restorePath(saved, id.copy(device = UUID.randomUUID()), FileQuery()))
        assertNull(FileCursor.restorePath(saved, id.copy(user = UUID.randomUUID()), FileQuery()))
        for (filter in listOf(FileQuery(name = "x"), FileQuery(room = first), FileQuery(FileCategory.FILE),
            FileQuery(retainedOnly = true))) assertNull(FileCursor.restorePath(saved, id, filter))
        assertEquals(ids.values.flatten(), (a.entries + b.entries + c.entries).map { it.media })
        assertEquals(2, db.files(FileQuery(FileCategory.IMAGE)).entries.size)
        val videos = db.automaticCandidates(20, pageSize = 2) { it.kind == AttachmentKind.VIDEO }.toList()
        assertEquals(listOf(ids.getValue(first)[2], ids.getValue(last)[2]), videos.map { it.media })
        assertEquals(ids.getValue(first)[2], db.automaticCandidates(19, pageSize = 1) {
            it.kind == AttachmentKind.VIDEO
        }.single().media)
        assertTrue(db.automaticCandidates(9) { true }.toList().isEmpty())
        assertEquals(ids.getValue(first)[1], db.files(FileQuery(FileCategory.FILE, "im-1", first)).entries.single().media)
        assertTrue(db.files(FileQuery(name = "正文")).entries.isEmpty())
        assertTrue(runCatching { db.files(FileQuery(name = "x"), a.next) }.isFailure)
        val stranger = RoomHistory(context, id.copy(device = UUID.randomUUID()))
        assertTrue(runCatching { stranger.files(after = a.next) }.isFailure)
        assertTrue(stranger.files().entries.isEmpty())
        val selected = a.entries.first()
        val withdrawn = c.entries.last()
        db.checkFileAccess(selected.room, selected.message, selected.media)
        db.checkFileAccess(withdrawn.room, withdrawn.message, withdrawn.media)
        assertTrue(runCatching { db.checkFileAccess(selected.room, selected.message, withdrawn.media) }.isFailure)
        assertTrue(runCatching { stranger.checkFileAccess(selected.room, selected.message, selected.media) }.isFailure)
        db.saveDirectory(listOf(ready(last)))
        assertTrue(runCatching { db.checkFileAccess(selected.room, selected.message, selected.media) }.isFailure)
        assertEquals(ids.getValue(last), db.files(after = restored.first()).entries.map { it.media })
        val removed = event(2, RoomEventPayload.newBuilder().setMessageTombstone(
            RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(last.wireBytes())
                .setMessageId(message.wireBytes()).setRoomSequence(2).setMessageRevision(2)))
        db.synchronize(last, 10) { page(removed).toBuilder().setRoomId(last.wireBytes()).build() }
        assertTrue(runCatching { db.checkFileAccess(withdrawn.room, withdrawn.message, withdrawn.media) }.isFailure)
        assertTrue(db.files().entries.isEmpty())
    }

    @Test fun historyFiltersUseWireKindsAuthorsAndOriginalRanges() = runBlocking {
        val other = UUID.randomUUID()
        fun media(seq: Long, kind: MediaKind, sender: UUID): GroupEvent {
            val asset = UUID.randomUUID().wireBytes()
            val hint = MediaPresentation.newBuilder().setMediaId(asset).setKind(kind)
                .setContentType("application/octet-stream").setByteCount(1)
                .setResourceDescriptor(RoomResourceDescriptor.newBuilder().setMediaId(asset)
                    .setContentType("application/octet-stream").setByteCount(1).setDisplayName("原件$seq"))
            val value = accepted().payload.messageAccepted.toBuilder().setMessageId(UUID.randomUUID().wireBytes())
                .setRoomSequence(seq).setServerCreatedAtMs(seq * 100).setSenderUserId(sender.wireBytes())
                .setText("标记ＡＢＣ$seq").addMediaIds(asset).addMediaPresentations(hint)
            return event(seq, RoomEventPayload.newBuilder().setMessageAccepted(value))
        }
        history().synchronize(room, 10) {
            page(media(1, MediaKind.MEDIA_KIND_IMAGE, other), media(2, MediaKind.MEDIA_KIND_VIDEO, id.user),
                media(3, MediaKind.MEDIA_KIND_AUDIO, other), media(4, MediaKind.MEDIA_KIND_FILE, other),
                media(5, MediaKind.MEDIA_KIND_ANIMATED_IMAGE, other))
        }
        // A completed legacy import has no pending work and only knows the message body.
        val legacy = com.composeim.search.SearchIndex.open(context, "rooms-${id.user}-${id.device}").use { index ->
            index.apply(history().messages(room).map { row ->
                com.composeim.search.Change.Upsert(com.composeim.search.Document(row.id.toString(), room.toString(),
                    row.revision, row.createdAtMillis, mapOf("text" to row.text)))
            })
            index.generation
        }
        android.database.sqlite.SQLiteDatabase.openDatabase(historyFile(context.noBackupFilesDir, id).path, null, 0).use {
            it.execSQL("CREATE TABLE IF NOT EXISTS search_target(slot INTEGER PRIMARY KEY, token TEXT NOT NULL)")
            it.execSQL("INSERT OR REPLACE INTO search_target VALUES(1,?)", arrayOf(legacy))
            it.execSQL("DELETE FROM search_pending")
        }
        val file = history().searchPages("原件４", null, HistoryFilter.TEXT).single().hits.single()
        assertEquals("原件4", file.text)
        assertEquals(com.composeim.search.TextRange(0, 3), file.matches.single())
        assertEquals(file, history().searchPages("原件4", room, HistoryFilter.TEXT, sender = other).single().hits.single())
        assertTrue(history().searchPages("4 · 原件", room, HistoryFilter.FILE).single().hits.isEmpty())
        val cases = mapOf(HistoryFilter.MEDIA to listOf(5, 4, 3, 2, 1), HistoryFilter.VISUAL to listOf(5, 2, 1),
            HistoryFilter.IMAGE to listOf(5, 1), HistoryFilter.AUDIO to listOf(3),
            HistoryFilter.VIDEO to listOf(2), HistoryFilter.FILE to listOf(4))
        for ((filter, expected) in cases) {
            val pages = history().searchPages("原件", room, filter, size = 1).toList()
            assertEquals(expected, pages.map { it.hits.single().text.last().digitToInt() })
            assertFalse(pages.last().more)
        }
        val clock = history().searchPages("", room, HistoryFilter.TEXT, from = 200, through = 300).single()
        assertEquals(listOf(other, id.user), clock.hits.map { it.sender })
        val all = history().searchPages("abc", room, HistoryFilter.TEXT).single()
        assertEquals(5, all.hits.size)
        assertEquals(1, all.hits.count { it.sender == id.user })
        val hits = history().searchPages("abc", room, HistoryFilter.TEXT, through = 400, sender = other).single().hits
        assertEquals(listOf("标记ＡＢＣ4", "标记ＡＢＣ3", "标记ＡＢＣ1"), hits.map { it.text })
        assertTrue(hits.all { it.matches.single() == com.composeim.search.TextRange(2, 3) })
        assertTrue(history().searchPages("", room, HistoryFilter.IMAGE, sender = id.user).single().hits.isEmpty())
    }

    @Test fun senderPagesRecheckWithdrawalsWhenResumed() = runBlocking {
        val second = accepted().payload.messageAccepted.toBuilder().setRoomSequence(2).setMessageId(UUID.randomUUID().wireBytes())
        history().synchronize(room, 10) { page(accepted(), event(2, RoomEventPayload.newBuilder().setMessageAccepted(second))) }
        val pages = mutableListOf<HistoryPage>()
        history().searchPages("", room, HistoryFilter.TEXT, size = 1, sender = id.user).collect {
            pages.add(it)
            if (it.more) {
                val tombstone = RoomMessageTombstonePayload.newBuilder().setKindValue(1).setRoomId(room.wireBytes())
                    .setMessageId(message.wireBytes()).setRoomSequence(3).setMessageRevision(3)
                history().synchronize(room, 10) { page(event(3, RoomEventPayload.newBuilder().setMessageTombstone(tombstone))) }
            }
        }
        assertEquals(listOf(1, 0), pages.map { it.hits.size })
        assertFalse(pages.last().more)
    }

    @Test fun candidatePagesSkipFalsePositivesAndKeepExactBoundaries() = runBlocking {
        val rows = (1L..310L).map { seq ->
            val body = accepted().payload.messageAccepted.toBuilder()
                .setMessageId(UUID(3, seq).wireBytes()).setRoomSequence(seq).setServerCreatedAtMs(seq)
            when (seq) {
                1L -> body.setText("文档 HTTPS://example.org/first")
                106L -> body.setText("文档").addEntities(TextSpan(0, 2, TextStyleKind.LINK, "https://example.org/mid").wire())
                310L -> body.setText("文档 http://example.org/last")
                else -> body.setText("http 不是链接").addEntities(TextSpan(0, 4, TextStyleKind.BOLD).wire())
            }
            event(seq, RoomEventPayload.newBuilder().setMessageAccepted(body))
        }
        history().synchronize(room, 500) { page(*rows.toTypedArray()) }
        val links = history().searchPages("", room, HistoryFilter.LINK, size = 1).toList()
        assertEquals(listOf(310L, 106L, 1L), links.map { it.hits.single().time })
        assertEquals(listOf(true, true, false), links.map { it.more })
        val full = history().searchPages("", room, HistoryFilter.TEXT, from = 11, through = 310, size = 150).toList()
        assertEquals(listOf(150, 150), full.map { it.hits.size })
        assertEquals((310L downTo 11L).toList(), full.flatMap { it.hits }.map { it.time })
        assertFalse(full.last().more)
    }

    @Test fun cancelledScanStopsDecodingAndReleasesItsReader() = runBlocking {
        val second = accepted().payload.messageAccepted.toBuilder().setRoomSequence(2).setMessageId(UUID.randomUUID().wireBytes())
        history().synchronize(room, 10) { page(accepted(), event(2, RoomEventPayload.newBuilder().setMessageAccepted(second))) }
        val selection = HistorySelection(HistoryFilter.TEXT, Long.MIN_VALUE, Long.MAX_VALUE, id.user)
        var examined = 0
        val job = launch {
            val running = coroutineContext.job
            history().filteredPage(room, selection, null, 50) {
                examined++
                running.cancel()
                it.searchHit(room, HistoryFilter.TEXT, null)
            }
            fail("Cancelled page was returned")
        }
        job.join()
        assertTrue(job.isCancelled)
        assertEquals(1, examined)
        assertEquals(2, history().searchPages("", room, HistoryFilter.TEXT, sender = id.user).single().hits.size)
    }

    @Test fun membershipChangedDuringPageSuppressesAlreadyReadRows() = runBlocking {
        membership(1, true)
        history().synchronize(room, 10) { page(accepted()) }
        val selection = HistorySelection(HistoryFilter.TEXT, Long.MIN_VALUE, Long.MAX_VALUE, id.user)
        val result = history().filteredPage(room, selection, null, 50) { row ->
            runBlocking {
                membership(2, false)
                membership(3, true)
            }
            row.searchHit(room, HistoryFilter.TEXT, null)
        }
        assertEquals(3L, history().currentMembership(room))
        assertTrue(result.hits.isEmpty())
        assertNull(result.next)
    }

    @Test fun filteredSearchDiscardsBufferedLinksAcrossRejoin() = runBlocking {
        membership(1, true)
        fun link(seq: Long) = event(seq, RoomEventPayload.newBuilder().setMessageAccepted(
            accepted().payload.messageAccepted.toBuilder().setMessageId(UUID.randomUUID().wireBytes())
                .setRoomSequence(seq).setText("https://example.org/$seq")))
        history().synchronize(room, 10) { page(link(1), link(2), link(3)) }
        val pages = mutableListOf<HistoryPage>()
        history().searchPages("", room, HistoryFilter.LINK, size = 1).collect { result ->
            pages.add(result)
            if (pages.size == 1) {
                membership(2, false)
                membership(3, true)
                history().synchronize(room, 10) { page(link(1), link(2)) }
            }
        }
        assertEquals(listOf("https://example.org/3"), pages.flatMap { it.hits }.map { it.text })
        assertFalse(pages.last().more)
    }

    @Test fun existingRemovalIsMigratedAndLateDirectoryCannotRestorePreview() = runBlocking {
        membership(1, false)
        val directory = context.noBackupFilesDir
        android.database.sqlite.SQLiteDatabase.openDatabase(historyFile(directory, id).path, null, 0).use {
            it.execSQL("DROP TABLE room_access")
        }
        history().synchronize(room, 10) { page(accepted()) }
        val stale = Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1),
            ConversationStatus.Ready(1, 0, 0, 0, 1, null), ConversationDetails(name = "旧群"))
        history().saveDirectory(listOf(stale))
        assertEquals(1, history().directory(mapOf(room to stale.details)).size)
        android.database.sqlite.SQLiteDatabase.openDatabase(
            directory.resolve("personal-${id.user}-${id.device}.sqlite").path, null, 0).use { it.version = 0 }
        assertTrue(PersonalSync(context, id).conversationDetails().getValue(room).groupRevoked)
        assertTrue(history().messages(room).isEmpty())
        history().saveDirectory(listOf(stale))
        assertTrue(history().directory(mapOf(room to stale.details)).isEmpty())
        membership(2, true)
        history().saveDirectory(listOf(stale))
        assertTrue(history().directory(mapOf(room to stale.details)).isEmpty())
    }

    @Test fun failedPurgeRollsBackMembershipAndHistoryTogether() = runBlocking {
        membership(1, true)
        history().synchronize(room, 10) { page(accepted()) }
        fun sql(statement: String) = android.database.sqlite.SQLiteDatabase.openDatabase(
            historyFile(context.noBackupFilesDir, id).path, null, 0).use { it.execSQL(statement) }
        sql("""CREATE TRIGGER interrupt_cleanup BEFORE DELETE ON messages
            BEGIN SELECT RAISE(ABORT,'cleanup interrupted'); END""")
        var acknowledged = false
        val failure = runCatching { membership(2, false) { acknowledged = true } }.exceptionOrNull()
        assertTrue(failure is android.database.sqlite.SQLiteException && failure.message.orEmpty().contains("cleanup interrupted"))
        assertFalse(acknowledged)
        val local = PersonalSync(context, id)
        assertEquals(SyncPosition(1, 1, 1), local.position())
        assertFalse(local.conversationDetails().getValue(room).groupRevoked)
        assertEquals(message, history().messages(room).single().id)
        sql("DROP TRIGGER interrupt_cleanup")
        membership(2, false)
        assertTrue(local.conversationDetails().getValue(room).groupRevoked)
        assertTrue(history().messages(room).isEmpty())
        assertTrue(runCatching { history().applyTail(room, tail(1, 1, accepted()), 0, 1) }.isFailure)
    }

    @Test fun scannedRangesKeepGapsAndMergeOutOfOrderEdits() = runBlocking {
        val update = edit(7)
        val coverage = history().applyTail(room, tail(6, 8, update), 0, 3)
        assertEquals(RoomCoverage(0, 8, 0, listOf(1L..5L)), coverage)
        val first = accepted()
        val earlier = tail(1, 3, first)
        assertEquals(listOf(4L..5L), history().applyTail(room, earlier, 4, 3).gaps)
        assertEquals("新正文", history().messages(room).single().text)
        assertEquals(3L, history().coverage(room).through)
        assertEquals(8L, history().synchronize(room, 5) {
            assertEquals(3L, it.afterRoomSequence)
            page(update)
        })
        assertEquals(RoomCoverage(8, 8, 0, emptyList()), history().coverage(room))
        assertEquals(1, history().messages(room).size)
        val changed = runCatching { history().applyTail(room, tail(1, 3, accepted()), 4, 3) }
        assertTrue(changed.exceptionOrNull() is InvalidFrame)
        assertEquals("新正文", history().messages(room).single().text)
    }

    @Test fun trimmingAlreadyAppliedEventsDoesNotHideLocalHistory() = runBlocking {
        history().applyTail(room, tail(1, 4, accepted()), 0, 4)
        val coverage = history().applyTail(room, tail(5, 8, trimmed = 4), 0, 4)
        assertFalse(coverage.historyIncomplete)
        assertEquals(message, history().messages(room).single().id)
    }

    @Test fun trimmedPrefixAndFilteredPageNeverInventMissingEvents() = runBlocking {
        val coverage = history().applyTail(room, tail(5, 8, trimmed = 4), 0, 4)
        assertEquals(RoomCoverage(8, 8, 4, emptyList(), historyIncomplete = true), coverage)
        assertEquals(coverage, history().applyTail(room, tail(6, 8), 0, 3))
        assertFalse(history().coverage(UUID.randomUUID()).historyIncomplete)
        assertTrue(history().messages(room).isEmpty())
        val invalid = runCatching { history().applyTail(room, tail(4, 6), 6, 3) }
        assertTrue(invalid.exceptionOrNull() is InvalidFrame)
    }
}

internal suspend fun awaitIndex(context: android.content.Context, id: Identity, query: String, count: Int) = withTimeout(10_000) {
    while (true) {
        delay(50)
        if (!testIndex(context, id).exists()) continue
        // Read the derived store directly. RoomHistory.search would repair the queue itself.
        val actual = com.composeim.search.SearchIndex.open(context, "rooms-${id.user}-${id.device}",
            com.composeim.search.TextMode.COMPATIBILITY_CASE_INSENSITIVE).use {
            it.search(SearchRequest(query)).hits.size
        }
        if (actual == count) break
    }
}

internal fun testIndex(context: android.content.Context, id: Identity): java.io.File {
    val name = "rooms-${id.user}-${id.device}"
    val digest = java.security.MessageDigest.getInstance("SHA-256").digest(name.encodeToByteArray())
        .joinToString("") { "%02x".format(it) }
    return context.noBackupFilesDir.resolve("search-$digest.db")
}

internal fun deleteTestIndex(context: android.content.Context, id: Identity) {
    val file = testIndex(context, id)
    check(file.exists() && android.database.sqlite.SQLiteDatabase.deleteDatabase(file))
}
