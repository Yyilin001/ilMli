package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.ServerFailure
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.*
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class PersonalSyncTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val id = Identity(UUID.randomUUID(), UUID.randomUUID())
    private fun reopen() = PersonalSync(context, id)
    private val ok = Envelope.newBuilder().setAcknowledged(Acknowledged.getDefaultInstance()).build()

    private fun record(seq: Long) = SyncRecord.newBuilder().setSourceEventId(UUID.randomUUID().wireBytes())
        .setUserSyncSequence(seq).setPayload(PersonalSyncPayload.newBuilder().setUserBlock(
            PersonalUserBlockPayload.newBuilder().setTargetUserId(UUID.randomUUID().wireBytes())
                .setIsBlocked(true).setUpdatedAtMs(100))).build()

    private fun batch(vararg records: SyncRecord, receipt: String = "receipt") =
        Envelope.newBuilder().setSyncBatch(SyncBatch.newBuilder().setGeneration(1)
            .setCapabilityProfile("base").setNextSyncToken("next").setSyncReceipt(receipt)
            .addAllRecords(records.toList())).build()

    @Test fun internalReadReceiptCandidateRejectsEntireBatchBeforeAck() = runBlocking<Unit> {
        val candidate = DirectReadReceiptCandidatePayload.newBuilder()
            .setRoomId(UUID.randomUUID().wireBytes()).setReaderUserId(UUID.randomUUID().wireBytes())
            .setReadThroughRoomSequence(42).setRecordedAtMs(100)
        val internal = record(2).toBuilder().setPayload(
            PersonalSyncPayload.newBuilder().setDirectReadReceiptCandidate(candidate)).build()
        val failure = runCatching {
            reopen().synchronize(Exchange { request, _, _ ->
                check(request.hasSyncPull()) { "Internal payload was acknowledged" }
                batch(record(1), internal)
            })
        }.exceptionOrNull()
        assertTrue(failure is InvalidFrame)
        assertEquals(0L, reopen().position().applied)
        assertTrue(reopen().blocked().isEmpty())
    }

    @Test fun roomHeadsDoNotRewindAuthorizeOrSurviveRevocation() = runBlocking<Unit> {
        val room = UUID.randomUUID()
        fun head(seq: Long, position: Long, revision: Long, badId: Boolean = false) =
            record(seq).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setRoomHead(
                PersonalRoomHeadPayload.newBuilder().setRoomId(room.wireBytes()).setRoomSequence(position)
                    .setMembershipRevision(revision).apply {
                        if (badId) messageId = com.google.protobuf.ByteString.copyFromUtf8("bad")
                    })).build()
        var acks = 0
        suspend fun apply(vararg records: SyncRecord) = reopen().synchronize(Exchange { request, _, _ ->
            if (request.hasSyncPull()) batch(*records) else { acks++; ok }
        })
        assertTrue(runCatching { apply(head(1, 9, 2), head(2, 0, 2)) }.exceptionOrNull() is InvalidFrame)
        assertTrue(reopen().roomHeads().isEmpty())
        assertEquals(0L, reopen().position().applied)
        apply(head(1, 9, 2), head(2, 5, 1))
        assertEquals(mapOf(room to 9L), reopen().roomHeads())
        assertTrue(reopen().conversationDetails().isEmpty())
        for (bad in listOf(head(3, 9, 3), head(3, 10, 1), head(3, 10, -1), head(3, 10, 2, true))) {
            assertTrue(runCatching { apply(bad) }.exceptionOrNull() is InvalidFrame)
            assertEquals(2L, reopen().position().applied)
        }
        assertEquals(1, acks)
        val revoke = record(3).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setMembershipChanged(
            GroupMembershipChangedPayload.newBuilder().setRoomId(room.wireBytes()).setTargetUserId(id.user.wireBytes())
                .setActionValue(2).setMembershipRevision(3))).build()
        apply(revoke, head(4, 10, 2))
        assertTrue(reopen().roomHeads().isEmpty())
        assertEquals(SyncPosition(1, 4, 4), reopen().position())
    }

    @Test fun noticesArePrivateOrderedAndValidatedBeforeAck() = runBlocking<Unit> {
        val room = UUID.randomUUID()
        fun notice(sequence: Long, position: Long, kind: Int, created: Long = 42) =
            record(sequence).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setTimelineActivity(
                PersonalTimelineActivityPayload.newBuilder().setRoomId(room.wireBytes())
                    .setTimelineSequence(position).setKindValue(kind).setServerCreatedAtMs(created))).build()
        var acknowledgements = 0
        suspend fun apply(vararg records: SyncRecord) = reopen().synchronize(Exchange { request, _, _ ->
            if (request.hasSyncPull()) batch(*records) else { acknowledgements++; ok }
        })
        val initial = notice(1, 9, 1)
        apply(initial, notice(2, 3, 2))
        val saved = reopen().timelineNotices(room)
        assertEquals(listOf(9L, 3L), saved.map { it.timelineSequence })
        assertEquals(TimelineNotice.Kind.entries.toList(), saved.map { it.kind })
        assertTrue(reopen().timelineNotices(UUID.randomUUID()).isEmpty())
        assertTrue(PersonalSync(context, id.copy(user = UUID.randomUUID())).timelineNotices(room).isEmpty())
        assertEquals(0L, reopen().ownReadThrough(room))
        assertTrue(RoomHistory(context, id).messages(room).isEmpty())
        val conflict = notice(3, 12, 1).toBuilder().setSourceEventId(initial.sourceEventId).build()
        for (bad in listOf(conflict, notice(3, 9, 1), notice(3, 0, 1), notice(3, 12, 0),
                notice(3, 12, 99), notice(3, 12, 2, -1))) {
            assertTrue(runCatching { apply(bad) }.exceptionOrNull() is InvalidFrame)
            assertEquals(SyncPosition(1, 2, 2), reopen().position())
        }
        assertEquals(1, acknowledgements)
        assertEquals(saved, reopen().timelineNotices(room))
        // Version 1 retained raw projections but had no ordered notice table.
        val file = context.noBackupFilesDir.resolve("personal-${id.user}-${id.device}.sqlite")
        android.database.sqlite.SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("DROP TABLE timeline_notices")
            db.version = 1
        }
        assertEquals(saved, reopen().timelineNotices(room))
        assertEquals(SyncPosition(1, 2, 2), reopen().position())
    }

    @Test fun preferencesRejectConflictsBeforeAcknowledging() = runBlocking {
        var acknowledgements = 0
        fun setting(seq: Long, revision: Long, direct: Boolean, time: Long = 100) =
            record(seq).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setReadReceiptPreferences(
                PersonalReadReceiptPreferencesPayload.newBuilder().setPreferenceRevision(revision)
                    .setAllowsDirectReadReceipts(direct).setAllowsGroupReadReceipts(true).setUpdatedAtMs(time))).build()
        suspend fun apply(vararg rows: SyncRecord) = reopen().synchronize(Exchange { request, _, _ ->
            if (request.hasSyncPull()) batch(*rows) else { acknowledgements++; ok }
        })
        apply(setting(1, 4, false), setting(2, 3, true), setting(3, 4, false))
        val expected = PreferenceSnapshot(id.user, 4, PrivacySetting.ReadReceipts(false, true))
        assertEquals(expected, reopen().preferences().single())
        assertFalse(reopen().allowsReadReceipt(ConversationKind.DIRECT))
        assertTrue(reopen().allowsReadReceipt(ConversationKind.GROUP))
        assertFalse(reopen().allowsReadReceipt(null))
        for (bad in listOf(setting(5, 5, false), setting(5, 5, true, 101), setting(5, 0, true), setting(5, 6, true, -1))) {
            assertTrue(runCatching { apply(setting(4, 5, true), bad) }.exceptionOrNull() is InvalidFrame)
            assertEquals(SyncPosition(1, 3, 3), reopen().position())
            assertEquals(expected, reopen().preferences().single())
        }
        assertEquals(1, acknowledgements)
        apply(setting(4, 5, true))
        assertTrue(reopen().allowsReadReceipt(ConversationKind.DIRECT))
    }

    @Test fun reopeningPrivacyDoesNotRevealReceiptsFromAnOlderRevision() = runBlocking {
        val room = UUID.randomUUID()
        val peer = UUID.randomUUID()
        suspend fun receipt(sequence: Long, viewerRevision: Long) {
            val event = record(sequence).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setDirectReadReceipt(
                PersonalDirectReadReceiptPayload.newBuilder().setRoomId(room.wireBytes()).setReaderUserId(peer.wireBytes())
                    .setIsVisible(true).setReadThroughRoomSequence(12).setRecordedAtMs(101)
                    .setViewerPreferenceRevision(viewerRevision))).build()
            reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(event) else ok })
        }
        suspend fun visible() = reopen().conversationDetails().getValue(room).peerReadThrough
        receipt(1, 1)
        assertEquals(12L, visible())
        reopen().rememberPreference(PreferenceSnapshot(id.user, 2, PrivacySetting.ReadReceipts(false, true)))
        assertNull(visible())
        reopen().rememberPreference(PreferenceSnapshot(id.user, 3, PrivacySetting.ReadReceipts(true, true)))
        assertNull(visible())
        receipt(2, 3)
        assertEquals(12L, visible())
    }

    @Test fun newerHttpValueSurvivesLateSyncAndStaleReceipts() = runBlocking {
        val newest = PreferenceSnapshot(id.user, 7, PrivacySetting.StrangerMessages(false))
        val old = newest.copy(revision = 6, setting = PrivacySetting.StrangerMessages(true))
        reopen().rememberPreference(newest)
        assertEquals(newest, reopen().rememberPreference(old))
        val late = record(1).toBuilder().setPayload(PersonalSyncPayload.newBuilder().setStrangerMessagePermission(
            PersonalStrangerMessagePermissionPayload.newBuilder().setRevision(6).setAllowsStrangerMessages(true))).build()
        reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(late) else ok })
        assertEquals(newest, reopen().preferences().single())
        assertTrue(runCatching { reopen().rememberPreference(old.copy(revision = 7)) }.exceptionOrNull() is InvalidFrame)
        assertTrue(runCatching { reopen().rememberPreference(old.copy(user = UUID.randomUUID())) }.isFailure)
        assertTrue(PersonalSync(context, id.copy(device = UUID.randomUUID())).preferences().isEmpty())
        assertTrue(PersonalSync(context, id.copy(user = UUID.randomUUID())).preferences().isEmpty())
    }

    @Test fun invalidationHidesSameRevisionUntilNewerProfileArrives() = runBlocking {
        val room = UUID.randomUUID()
        val peer = UUID.randomUUID()
        suspend fun apply(seq: Long, payload: PersonalSyncPayload.Builder): ConversationDetails {
            val row = record(seq).toBuilder().setPayload(payload).build()
            reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(row) else ok })
            return reopen().conversationDetails().getValue(room)
        }
        fun profile(revision: Long) = PersonalSyncPayload.newBuilder().setDirectRoomProfile(
            PersonalDirectRoomProfilePayload.newBuilder().setRoomId(room.wireBytes())
                .setTargetUserId(peer.wireBytes()).setDisplayName("名称$revision").setRevision(revision))
        fun invalidation(state: Int) = PersonalSyncPayload.newBuilder().setProfileInvalidation(
            PersonalProfileInvalidationPayload.newBuilder().setUserId(peer.wireBytes())
                .setMinimumProfileRevision(2).setProfileStateValue(state))
        assertEquals("名称2", apply(1, profile(2)).name)
        assertTrue(runCatching { apply(2, invalidation(1)) }.exceptionOrNull() is InvalidFrame)
        val hidden = apply(2, invalidation(4))
        assertNull(hidden.name)
        assertEquals(2L, hidden.invalidatedThrough)
        assertEquals("名称3", apply(3, profile(3)).name)
    }

    @Test fun expiredPresentationCannotExposeAvatarOrRemark() = runBlocking {
        val profile = Profile(UUID.randomUUID(), 2, 1, "active", null, "旧名称", UUID.randomUUID())
        val lease = ProfileResult.Visible(profile, "备注", android.os.SystemClock.elapsedRealtime() + 150, id)
        assertEquals("备注", lease.name)
        kotlinx.coroutines.delay(lease.remainingMillis + 20)
        assertEquals(0L, lease.remainingMillis)
        assertNull(lease.profile)
        assertNull(lease.name)
    }

    @Test fun directPermissionOnlyChangesOnNewVersionsAndSystemAccountsRemainReadOnly() = runBlocking {
        val room = UUID.randomUUID()
        val peer = UUID.randomUUID()
        suspend fun apply(seq: Long, payload: PersonalSyncPayload.Builder): ConversationDetails {
            val row = record(seq).toBuilder().setPayload(payload).build()
            reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(row) else ok })
            return reopen().conversationDetails().getValue(room)
        }
        fun capability(version: Long, allowed: Boolean) = PersonalSyncPayload.newBuilder().setDirectSendingCapability(
            PersonalDirectSendingCapabilityPayload.newBuilder().setRoomId(room.wireBytes())
                .setCanSend(allowed).setStateVersion(version).setUpdatedAtMs(100))
        assertFalse(apply(1, capability(3, false)).allowsSending)
        assertFalse(apply(2, capability(2, true)).allowsSending)
        assertTrue(runCatching { apply(3, capability(3, true)) }.exceptionOrNull() is InvalidFrame)
        assertTrue(runCatching { apply(3, capability(0, true)) }.exceptionOrNull() is InvalidFrame)
        assertTrue(apply(3, capability(4, true)).allowsSending)
        val system = apply(4, PersonalSyncPayload.newBuilder().setDirectRoomProfile(
            PersonalDirectRoomProfilePayload.newBuilder().setRoomId(room.wireBytes())
                .setTargetUserId(peer.wireBytes()).setAccountKindValue(2).setDisplayName("系统通知").setRevision(1)))
        assertTrue(system.systemAccount)
        assertFalse(system.allowsSending)
    }

    @Test fun groupTitleSurvivesJoiningWithoutCreationAndSparseChanges() = runBlocking {
        val room = UUID.randomUUID()
        suspend fun apply(sequence: Long, payload: PersonalSyncPayload.Builder, expected: String?) {
            val value = record(sequence).toBuilder().setPayload(payload).build()
            reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(value) else ok })
            assertEquals(expected, reopen().conversationDetails()[room]?.name)
        }
        fun member(title: String, revision: Long) = PersonalSyncPayload.newBuilder().setMembershipChanged(
            GroupMembershipChangedPayload.newBuilder().setRoomId(room.wireBytes()).setTitle(title)
                .setActionValue(1).setMembershipRevision(revision).setTargetUserId(id.user.wireBytes()))
        apply(1, member("邀请群", 1), "邀请群")
        apply(2, PersonalSyncPayload.newBuilder().setOwnershipTransferred(
            GroupOwnershipTransferredPayload.newBuilder().setRoomId(room.wireBytes()).setTitle("新名称")), "新名称")
        apply(3, member("", 3), "新名称")
        apply(4, PersonalSyncPayload.newBuilder().setGroupDissolved(
            GroupDissolvedPayload.newBuilder().setRoomId(room.wireBytes()).setMembershipRevision(4)), null)
    }

    @Test fun revokedViewerCannotBeRestoredFromAnOldDirectoryOrAnotherMemberEvent() = runBlocking {
        val room = UUID.randomUUID()
        val history = RoomHistory(context, id)
        val row = Conversation(DirectoryEntry(room, ConversationKind.GROUP, 1, 1),
            ConversationStatus.Ready(0, 0, 0, 0, 0, null), ConversationDetails(name = "旧群名"))
        history.saveDirectory(listOf(row))
        suspend fun apply(seq: Long, revision: Long, member: UUID, grant: Boolean) {
            val payload = PersonalSyncPayload.newBuilder().setMembershipChanged(
                GroupMembershipChangedPayload.newBuilder().setRoomId(room.wireBytes()).setTitle("群名$revision")
                    .setTargetUserId(member.wireBytes()).setActionValue(if (grant) 1 else 2).setMembershipRevision(revision))
            val next = record(seq).toBuilder().setPayload(payload).build()
            reopen().synchronize(Exchange { request, _, _ -> if (request.hasSyncPull()) batch(next) else ok })
        }
        suspend fun restored() = history.directory(reopen().conversationDetails())
        apply(1, 1, id.user, true)
        assertEquals("群名1", restored().single().details.name)
        apply(2, 2, id.user, false)
        assertTrue(restored().isEmpty())
        apply(3, 3, UUID.randomUUID(), true)
        apply(4, 1, id.user, true)
        assertTrue(restored().isEmpty())
        assertTrue(runCatching { apply(5, 2, id.user, true) }.exceptionOrNull() is InvalidFrame)
        assertEquals(4L, reopen().position().acknowledged)
        apply(5, 4, id.user, true)
        assertEquals("群名4", reopen().conversationDetails().getValue(room).name)
        assertTrue(restored().isEmpty())
        history.saveDirectory(listOf(row.copy(entry = row.entry.copy(membership = 4))))
        assertEquals("群名4", restored().single().details.name)
    }

    @Test fun rejectGapAndConflictingReplay() = runBlocking {
        val first = record(1)
        val gap = runCatching { reopen().synchronize(Exchange { req, _, _ ->
            assertTrue(req.hasSyncPull())
            batch(first, record(3))
        }) }
        assertTrue(gap.exceptionOrNull() is InvalidFrame)
        assertEquals(SyncPosition(1, 0, 0), reopen().position())
        val saved = reopen().synchronize(Exchange { req, _, _ -> if (req.hasSyncPull()) batch(first) else ok })
        assertEquals(SyncPosition(1, 1, 1), saved)
        assertEquals(saved, reopen().synchronize(Exchange { req, _, _ ->
            assertTrue(req.hasSyncPull())
            batch(first)
        }))
        val conflict = runCatching { reopen().synchronize(Exchange { _, _, _ -> batch(record(1)) }) }
        assertTrue(conflict.exceptionOrNull() is InvalidFrame)
        assertEquals(saved, reopen().position())
    }

    @Test fun commitBeforeAckAndRecoverWithNewReceipt() = runBlocking {
        val dropped = IOException("ack lost")
        val result = runCatching { reopen().synchronize(Exchange { req, _, _ ->
            if (req.hasSyncPull()) batch(record(1), record(2)) else {
                assertEquals(2L, req.syncAck.highestContiguousSequence)
                throw dropped
            }
        }) }
        assertSame(dropped, result.exceptionOrNull())
        assertEquals(SyncPosition(1, 2, 0), reopen().position())
        var pulls = 0
        val saved = reopen().synchronize(Exchange { req, _, _ ->
            if (req.hasSyncPull()) {
                assertEquals(2L, req.syncPull.appliedSequence)
                if (pulls++ == 0) {
                    assertEquals("next", req.syncPull.syncToken)
                    throw ServerFailure("SYNC_TOKEN_INVALID", false, 0, 0uL)
                }
                assertEquals("", req.syncPull.syncToken)
                batch(receipt = "new")
            } else {
                assertEquals("new", req.syncAck.syncReceipt)
                assertEquals(2L, req.syncAck.highestContiguousSequence)
                ok
            }
        })
        assertEquals(2, pulls)
        assertEquals(SyncPosition(1, 2, 2), saved)
        assertEquals(saved, reopen().position())
        assertEquals(SyncPosition(1, 0, 0), PersonalSync(context, id.copy(device = UUID.randomUUID())).position())
    }
}
