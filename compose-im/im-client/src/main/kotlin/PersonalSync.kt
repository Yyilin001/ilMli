package com.composeim.client

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID

data class ConversationDetails(
    val name: String? = null, val target: UUID? = null, val pinned: Boolean = false,
    val archived: Boolean = false, val muteUntilMillis: Long = 0, val revision: Long = 0,
    val peerReadThrough: Long? = null,
    val profileRevision: Long = 0, val aliasRevision: Long = 0, val invalidatedThrough: Long = 0,
    val systemAccount: Boolean = false, val directCanSend: Boolean? = null,
    val groupRevoked: Boolean = false, val viewerMembershipRevision: Long = 0,
    val roomFrozen: Boolean = false,
    val groupRoleRestricted: Boolean = false,
) {
    val allowsSending get() = !roomFrozen && !groupRoleRestricted && !systemAccount && directCanSend != false
}

/** Viewer-only timeline entries carry no message id and must never advance read receipts. */
data class TimelineNotice(val event: UUID, val timelineSequence: Long, val kind: Kind, val createdAtMillis: Long) {
    enum class Kind { DIRECT_MESSAGE_RESTRICTED, SYSTEM_ACCOUNT_READ_ONLY }
}

data class ContactDirectory(val relationships: List<Relationship>, val blocked: Map<UUID, String?>)

data class SyncPosition(val generation: Long, val applied: Long, val acknowledged: Long)

internal fun interface Exchange {
    suspend fun request(body: Envelope, expected: BodyCase, alternative: BodyCase?): Envelope
}

/** Durable personal event journal and folded snapshot. One reader/writer gate per device identity. */
class PersonalSync internal constructor(
    directory: File, private val identity: Identity, private val onGroupCommit: () -> Unit = {},
) {
    constructor(context: Context, identity: Identity) : this(context.noBackupFilesDir, identity)

    private val file = File(directory, "personal-${identity.user}-${identity.device}.sqlite")
    private val gate = gates[(identity.hashCode() and Int.MAX_VALUE) % gates.size]

    private companion object {
        val gates = Array(32) { Mutex() }
    }

    private suspend fun <T> useStore(action: suspend Store.() -> T) = withContext(Dispatchers.IO) {
        gate.withLock {
            SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
                Store(db, identity.user, RoomAccess(db, historyFile(file.parentFile!!, identity))).action()
            }
        }
    }

    suspend fun preferences(): List<PreferenceSnapshot> = useStore {
        PreferenceKind.entries.mapNotNull { preference(it) }
    }

    internal suspend fun pendingPreferences() = useStore {
        PreferenceKind.entries.mapNotNull { pendingPreference(it) }
    }

    internal suspend fun queuePreference(change: PreferenceChange) = useStore { queue(change) }

    internal suspend fun deferPreference(change: PreferenceChange, until: Long) = useStore {
        delayPreference(change, until)
    }

    internal suspend fun finishPreference(change: PreferenceChange, result: PreferenceSnapshot?) = useStore {
        finish(change, result)
    }

    internal suspend fun activityPolicy(): PrivacySetting.LiveActivity = useStore {
        val kind = PreferenceKind.LIVE_ACTIVITY
        val confirmed = preference(kind)?.setting as? PrivacySetting.LiveActivity
        val pending = pendingPreference(kind)?.change?.setting as? PrivacySetting.LiveActivity
        PrivacySetting.LiveActivity(confirmed?.online != false && pending?.online != false,
            confirmed?.typing != false && pending?.typing != false)
    }

    internal suspend fun allowsReadReceipt(kind: ConversationKind?): Boolean = useStore {
        val key = PreferenceKind.READ_RECEIPTS
        listOfNotNull(preference(key)?.setting, pendingPreference(key)?.change?.setting).all {
            val value = it as PrivacySetting.ReadReceipts
            when (kind) {
                ConversationKind.DIRECT -> value.direct
                ConversationKind.GROUP -> value.group
                null -> value.direct && value.group
            }
        }
    }

    internal suspend fun rememberPreference(snapshot: PreferenceSnapshot) = useStore {
        require(snapshot.user == identity.user && snapshot.revision >= 0)
        remember(snapshot)
    }

    internal suspend fun queueConversation(change: ConversationChange) = useStore { enqueueConversation(change) }
    internal suspend fun pendingConversations(room: UUID? = null) = useStore { conversations(room) }
    internal suspend fun finishConversation(change: ConversationChange, applied: Boolean) = useStore {
        settleConversation(change, applied)
    }

    suspend fun conversationDetails(): Map<UUID, ConversationDetails> = useStore {
        details()
    }

    suspend fun savedMessages(): List<Favorite> = useStore {
        records("favorite_snapshot").map { it.payload.favoriteSnapshot.favorite() }
            .sortedWith(compareByDescending<Favorite> { it.savedAtMillis }.thenByDescending { it.id.toString() })
    }

    suspend fun blocked(): Map<UUID, String?> = useStore { blockedContacts() }

    suspend fun contacts(): ContactDirectory = useStore {
        ContactDirectory(decodeRelationships(relationships()), blockedContacts())
    }

    suspend fun relationships(): List<Relationship> = useStore { decodeRelationships(relationships()) }

    private fun decodeRelationships(records: List<SyncRecord>): List<Relationship> =
        records.map {
            val value = it.payload.relationship
            val target = value.targetUserId.wireUuid()
            val requestedBy = if (value.hasRequestedByUserId()) value.requestedByUserId.wireUuid() else null
            val state = when (value.stateValue) {
                2 -> when (requestedBy) {
                    target -> RelationshipStatus.INCOMING
                    identity.user -> RelationshipStatus.OUTGOING
                    else -> throw InvalidFrame("Invalid friend request")
                }
                3 -> RelationshipStatus.ACCEPTED
                else -> throw InvalidFrame("Invalid relationship")
            }
            Relationship(target, state, value.updatedAtMs)
        }

    internal suspend fun roomHeads(): Map<UUID, Long> = useStore {
        records("room_head").associate { it.payload.roomHead.run { roomId.wireUuid() to roomSequence } }
    }

    suspend fun timelineNotices(room: UUID): List<TimelineNotice> = useStore { notices(room) }

    suspend fun ownReadThrough(room: UUID): Long = useStore {
        record("own_read_watermark", room.toString())?.payload?.ownReadWatermark?.readThroughRoomSequence ?: 0L
    }

    suspend fun position() = useStore { position() }

    suspend fun synchronize(session: RealtimeSession, requireSnapshot: Boolean = false): SyncPosition {
        require(identity == Identity(session.info.user, session.info.device))
        return synchronize(Exchange { body, expected, other ->
            if (other == null) session.request(body, expected) else session.request(body, expected, other)
        }, requireSnapshot)
    }

    internal suspend fun synchronize(transport: Exchange, requireSnapshot: Boolean = false) = useStore {
        var rebuild = requireSnapshot
        var preparing = 0
        while (true) {
            if (reset() != null) {
                completeReset(transport)
                onGroupCommit()
                rebuild = false
            }
            val before = position()
            val token = if (rebuild) "" else token()
            val pull = SyncPull.newBuilder().setMaxRecords(500).setSyncToken(token)
                .setLocalGeneration(before.generation).setAppliedSequence(before.applied).setRequireSnapshot(rebuild)
            val response = try {
                transport.request(Envelope.newBuilder().setSyncPull(pull).build(), BodyCase.SYNC_BATCH, BodyCase.RESET_REQUIRED)
            } catch (error: ServerFailure) {
                if ((error.code == "RESET_PREPARING" || (rebuild && error.code == "UNAVAILABLE")) && error.retryable &&
                    error.retryAfterSeconds in 0..10 && preparing++ < 12) {
                    kotlinx.coroutines.delay(error.retryAfterSeconds.coerceAtLeast(1) * 1000)
                    continue
                }
                if (error.code != "SYNC_TOKEN_INVALID" || error.retryable || token.isEmpty()) throw error
                discardToken()
                continue
            }
            kotlinx.coroutines.currentCoroutineContext().ensureActive()
            if (response.hasResetRequired()) {
                beginReset(response.resetRequired)
                continue
            }
            valid(!rebuild && response.hasSyncBatch())
            val batch = response.syncBatch
            val ack = applyBatch(batch, onGroupCommit)
            if (ack != null) {
                val confirmed = transport.request(Envelope.newBuilder().setSyncAck(ack).build(), BodyCase.ACKNOWLEDGED, null)
                valid(confirmed.hasAcknowledged())
                confirm(ack)
            }
            if (!batch.hasMore) break
        }
        position()
    }
}

private fun PersonalSyncPayload.groupTitle(): String? = when {
    hasGroupCreated() -> groupCreated.title
    hasMembershipChanged() -> membershipChanged.title
    hasOwnershipTransferred() -> ownershipTransferred.title
    else -> null
}?.takeIf { it.isNotBlank() }

private class Store(private val db: SQLiteDatabase, private val user: UUID, private val access: RoomAccess) {
    init {
        db.execSQL("CREATE TABLE IF NOT EXISTS cursor(id INTEGER PRIMARY KEY, gen INTEGER, applied INTEGER, ack INTEGER, token TEXT, receipt TEXT)")
        db.execSQL("INSERT OR IGNORE INTO cursor VALUES(1,1,0,0,'','')")
        db.execSQL("CREATE TABLE IF NOT EXISTS events(seq INTEGER PRIMARY KEY, record BLOB NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS projection(kind TEXT, entity TEXT, record BLOB, PRIMARY KEY(kind,entity))")
        db.execSQL("""CREATE TABLE IF NOT EXISTS group_access(
            room TEXT PRIMARY KEY, revision INTEGER NOT NULL, event TEXT NOT NULL, member INTEGER NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS preference_cache(
            kind TEXT PRIMARY KEY, owner TEXT NOT NULL, revision INTEGER NOT NULL, value TEXT NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS preference_work(
            kind TEXT PRIMARY KEY, owner TEXT NOT NULL, operation TEXT NOT NULL UNIQUE,
            revision INTEGER NOT NULL, baseline TEXT NOT NULL, desired TEXT NOT NULL,
            deadline INTEGER NOT NULL, retry_at INTEGER NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS conversation_work(
            room TEXT PRIMARY KEY, operation TEXT UNIQUE NOT NULL, command BLOB NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS conversation_confirmed(
            room TEXT PRIMARY KEY, revision INTEGER NOT NULL, pinned INTEGER NOT NULL,
            archived INTEGER NOT NULL, muted INTEGER NOT NULL)""")
        db.execSQL("CREATE TABLE IF NOT EXISTS reset(id INTEGER PRIMARY KEY, request BLOB, manifest BLOB)")
        db.execSQL("CREATE TABLE IF NOT EXISTS pages(idx INTEGER PRIMARY KEY, page BLOB NOT NULL)")
        // Earlier installations tracked removals only in the personal store.
        if (db.version == 0) {
            val existing = db.rawQuery("SELECT 1 FROM group_access LIMIT 1", null).use { it.moveToFirst() }
            if (existing) access.attach()
            transaction {
                if (existing) {
                    access.begin()
                    db.rawQuery("SELECT room,revision,member FROM group_access", null).use {
                        while (it.moveToNext()) access.update(it.getString(0), it.getLong(1), it.getInt(2) == 1)
                    }
                }
                db.version = 1
            }
        }
        if (db.version == 1) transaction {
            db.execSQL("""CREATE TABLE IF NOT EXISTS timeline_notices(
                event TEXT PRIMARY KEY, room TEXT NOT NULL, position INTEGER NOT NULL, kind INTEGER NOT NULL,
                created INTEGER NOT NULL, UNIQUE(room,position))""")
            for (record in records("timeline_activity")) {
                record.key()
                saveNotice(record)
            }
            db.version = 2
        }
    }

    private fun saveNotice(record: SyncRecord) = with(record.payload.timelineActivity) {
        val event = record.sourceEventId.wireUuid().toString()
        val room = roomId.wireUuid().toString()
        db.rawQuery("""SELECT event,room,position,kind,created FROM timeline_notices
            WHERE event=? OR (room=? AND position=?)""", arrayOf(event, room, timelineSequence.toString())).use {
            if (it.moveToFirst()) {
                valid(it.getString(0) == event && it.getString(1) == room && it.getLong(2) == timelineSequence &&
                    it.getInt(3) == kindValue && it.getLong(4) == serverCreatedAtMs)
                return@with
            }
        }
        db.execSQL("INSERT INTO timeline_notices VALUES(?,?,?,?,?)",
            arrayOf<Any>(event, room, timelineSequence, kindValue, serverCreatedAtMs))
    }

    fun notices(room: UUID) = db.rawQuery("""SELECT event,position,kind,created FROM timeline_notices
        WHERE room=? ORDER BY position DESC""", arrayOf(room.toString())).use { rows ->
        buildList {
            while (rows.moveToNext()) add(TimelineNotice(UUID.fromString(rows.getString(0)), rows.getLong(1),
                TimelineNotice.Kind.entries[rows.getInt(2) - 1], rows.getLong(3)))
        }
    }

    private inline fun <T> transaction(body: () -> T): T {
        db.beginTransaction()
        try {
            val result = body()
            db.setTransactionSuccessful()
            return result
        } finally { db.endTransaction() }
    }

    fun position() = db.rawQuery("SELECT gen,applied,ack FROM cursor", null).use {
        check(it.moveToFirst())
        SyncPosition(it.getLong(0), it.getLong(1), it.getLong(2))
    }

    fun token() = db.rawQuery("SELECT token FROM cursor", null).use { check(it.moveToFirst()); it.getString(0) }
    fun discardToken() = db.execSQL("UPDATE cursor SET token='',receipt=''")

    fun pendingPreference(kind: PreferenceKind): PendingPreference? =
        db.rawQuery("""SELECT owner,operation,revision,baseline,desired,deadline,retry_at
            FROM preference_work WHERE kind=?""", arrayOf(kind.key)).use {
            if (!it.moveToFirst()) return@use null
            valid(it.getString(0) == user.toString() && it.getLong(6) >= 0)
            val previous = PreferenceSnapshot(user, it.getLong(2), org.json.JSONObject(it.getString(3)).setting(kind))
            val desired = org.json.JSONObject(it.getString(4)).setting(kind)
            PendingPreference(PreferenceChange(previous, desired, UUID.fromString(it.getString(1)), it.getLong(5)), it.getLong(6))
        }

    fun queue(change: PreferenceChange) = transaction {
        val previous = change.previous
        require(previous.user == user)
        val kind = change.setting.kind
        val prior = pendingPreference(kind)
        if (prior != null) {
            if (prior.change != change) throw PreferenceInProgress()
            return@transaction prior
        }
        db.execSQL("INSERT INTO preference_work VALUES(?,?,?,?,?,?,?,0)", arrayOf<Any>(
            kind.key, user.toString(), change.operation.toString(), previous.revision,
            previous.setting.json().toString(), change.setting.json().toString(), change.deadline))
        PendingPreference(change, 0)
    }

    fun delayPreference(change: PreferenceChange, until: Long) {
        db.execSQL("UPDATE preference_work SET retry_at=max(retry_at,?) WHERE kind=? AND operation=?",
            arrayOf<Any>(until, change.setting.kind.key, change.operation.toString()))
    }

    fun finish(change: PreferenceChange, result: PreferenceSnapshot?) = transaction {
        require(change.previous.user == user)
        val kind = change.setting.kind
        val pending = pendingPreference(kind)
        if (pending?.change?.operation == change.operation) {
            valid(pending.change == change)
            db.delete("preference_work", "kind=? AND operation=?", arrayOf(kind.key, change.operation.toString()))
        }
        if (result != null) savePreference(result)
    }

    // The last confirmed value survives snapshot replacement and delayed operation receipts.
    fun preference(kind: PreferenceKind): PreferenceSnapshot? {
        val cached = db.rawQuery("SELECT owner,revision,value FROM preference_cache WHERE kind=?", arrayOf(kind.key)).use {
            if (!it.moveToFirst()) null else {
                valid(it.getString(0) == user.toString() && it.getLong(1) >= 0)
                PreferenceSnapshot(user, it.getLong(1), org.json.JSONObject(it.getString(2)).setting(kind))
            }
        }
        val projected = record(kind.projection, "singleton")?.payload?.privacy() ?: return cached
        valid(projected.setting.kind == kind)
        if (cached != null && cached.revision >= projected.revision) {
            valid(cached.revision != projected.revision || cached.setting == projected.setting)
            return cached
        }
        return PreferenceSnapshot(user, projected.revision, projected.setting)
    }

    fun remember(value: PreferenceSnapshot) = transaction { savePreference(value) }

    private fun savePreference(value: PreferenceSnapshot): PreferenceSnapshot {
        val old = preference(value.setting.kind)
        if (old != null && old.revision == value.revision) valid(old.setting == value.setting)
        val latest = if (old != null && old.revision > value.revision) old else value
        db.execSQL("INSERT OR REPLACE INTO preference_cache VALUES(?,?,?,?)",
            arrayOf<Any>(latest.setting.kind.key, user.toString(), latest.revision, latest.setting.json().toString()))
        return latest
    }

    fun conversations(room: UUID?): List<ConversationChange> {
        val query = "SELECT room,operation,command FROM conversation_work" +
            (if (room == null) "" else " WHERE room=?") + " ORDER BY rowid"
        return db.rawQuery(query, room?.let { arrayOf(it.toString()) }).use { rows ->
            buildList {
                while (rows.moveToNext()) {
                    val request = SetConversationState.parseFrom(rows.getBlob(2))
                    val change = with(request) { ConversationChange(roomId.wireUuid(), isPinned, isArchived,
                        muteUntilMs, expectedRevision, operationId.wireUuid(), firstSubmissionDeadlineMs) }
                    valid(rows.getString(0) == change.room.toString() && rows.getString(1) == change.operation.toString())
                    add(change)
                }
            }
        }
    }

    fun enqueueConversation(change: ConversationChange) = transaction {
        val previous = conversations(change.room).singleOrNull()
        if (previous != null) {
            if (previous != change) throw ConversationInProgress()
            return@transaction false
        }
        db.execSQL("INSERT INTO conversation_work VALUES(?,?,?)",
            arrayOf(change.room.toString(), change.operation.toString(), change.request().toByteArray()))
        true
    }

    fun settleConversation(change: ConversationChange, applied: Boolean) = transaction {
        val key = change.room.toString()
        val pending = conversations(change.room).singleOrNull()
        if (pending != change) return@transaction
        if (applied) {
            val revision = change.revision + 1
            val projected = record("conversation_state", key.uppercase())?.payload?.conversationState
            if (projected?.revision == revision) valid(projected.isPinned == change.pinned &&
                projected.isArchived == change.archived && projected.muteUntilMs == change.muteUntilMillis)
            if (projected == null || projected.revision < revision) {
                db.execSQL("""INSERT OR REPLACE INTO conversation_confirmed
                    SELECT ?,?,?,?,? WHERE NOT EXISTS(
                    SELECT 1 FROM conversation_confirmed WHERE room=? AND revision>=?)""",
                    arrayOf<Any>(key, revision, if (change.pinned) 1 else 0, if (change.archived) 1 else 0,
                        change.muteUntilMillis, key, revision))
            }
        }
        db.delete("conversation_work", "room=? AND operation=?", arrayOf(key, change.operation.toString()))
        Unit
    }

    fun details(): Map<UUID, ConversationDetails> {
        val result = mutableMapOf<UUID, ConversationDetails>()
        val policy = preference(PreferenceKind.READ_RECEIPTS)
        val paused = (pendingPreference(PreferenceKind.READ_RECEIPTS)?.change?.setting as? PrivacySetting.ReadReceipts)?.direct == false
        db.rawQuery("""SELECT entity,record FROM projection
            WHERE kind IN ('direct_room_profile','direct_sending_capability','conversation_state','room','group_title','direct_read_receipt') ORDER BY kind""", null).use { cursor ->
            while (cursor.moveToNext()) {
                val room = UUID.fromString(cursor.getString(0))
                val payload = SyncRecord.parseFrom(cursor.getBlob(1)).payload
                val prior = result[room] ?: ConversationDetails()
                result[room] = when {
                    payload.hasDirectRoomProfile() -> with(payload.directRoomProfile) {
                        prior.copy(name = displayName, target = targetUserId.wireUuid(), profileRevision = revision,
                            systemAccount = accountKind == AccountDisplayKind.ACCOUNT_DISPLAY_KIND_SYSTEM)
                    }
                    payload.hasDirectSendingCapability() -> prior.copy(directCanSend = payload.directSendingCapability.canSend)
                    payload.hasConversationState() -> with(payload.conversationState) {
                        prior.copy(pinned = isPinned, archived = isArchived, muteUntilMillis = muteUntilMs, revision = revision)
                    }
                    payload.hasDirectReadReceipt() -> with(payload.directReadReceipt) {
                        val granted = isVisible && !paused && (policy == null ||
                            ((policy.setting as PrivacySetting.ReadReceipts).direct && viewerPreferenceRevision >= policy.revision))
                        prior.copy(peerReadThrough = readThroughRoomSequence.takeIf { granted })
                    }
                    payload.hasGroupDissolved() -> prior.copy(name = null)
                    else -> payload.groupTitle()?.let { prior.copy(name = it) } ?: prior
                }
            }
        }
        // A verified receipt can arrive before the corresponding personal sync event.
        db.rawQuery("SELECT room,revision,pinned,archived,muted FROM conversation_confirmed", null).use { rows ->
            while (rows.moveToNext()) {
                val room = UUID.fromString(rows.getString(0))
                val prior = result[room] ?: ConversationDetails()
                if (rows.getLong(1) > prior.revision) result[room] = prior.copy(revision = rows.getLong(1),
                    pinned = rows.getInt(2) != 0, archived = rows.getInt(3) != 0, muteUntilMillis = rows.getLong(4))
            }
        }
        db.rawQuery("SELECT room,revision,member FROM group_access", null).use { access ->
            while (access.moveToNext()) {
                val room = UUID.fromString(access.getString(0))
                val current = result[room] ?: ConversationDetails()
                val denied = access.getInt(2) == 0
                result[room] = current.copy(name = current.name.takeUnless { denied },
                    groupRevoked = denied, viewerMembershipRevision = access.getLong(1))
            }
        }
        // The alias and profile invalidations are keyed by peer, not by conversation.
        val direct = result.entries.mapNotNull { (room, details) -> details.target?.let { it to room } }.toMap()
        if (direct.isNotEmpty()) {
            db.rawQuery("""SELECT entity,record FROM projection
                WHERE kind IN ('contact_alias','profile_invalidation','user_block')""", null).use { cursor ->
                while (cursor.moveToNext()) {
                    val room = direct[UUID.fromString(cursor.getString(0))] ?: continue
                    val payload = SyncRecord.parseFrom(cursor.getBlob(1)).payload
                    val prior = result.getValue(room)
                    result[room] = when {
                        payload.hasContactAlias() -> prior.copy(aliasRevision = payload.contactAlias.revision)
                        payload.hasUserBlock() -> prior.copy(name = null, target = null)
                        else -> {
                            val minimum = payload.profileInvalidation.minimumProfileRevision
                            prior.copy(name = prior.name.takeIf { prior.profileRevision > minimum }, invalidatedThrough = minimum)
                        }
                    }
                }
            }
        }
        return result.toMap()
    }

    fun blockedContacts(): Map<UUID, String?> =
        db.rawQuery("SELECT record FROM projection WHERE kind='user_block' ORDER BY entity", null).use {
            buildMap {
                while (it.moveToNext()) {
                    val row = SyncRecord.parseFrom(it.getBlob(0)).payload.userBlock
                    valid(row.isBlocked)
                    put(row.targetUserId.wireUuid(), if (row.hasTargetHandle()) row.targetHandle else null)
                }
            }
        }

    fun relationships(): List<SyncRecord> = records("relationship")

    fun records(kind: String): List<SyncRecord> =
        db.rawQuery("SELECT record FROM projection WHERE kind=? ORDER BY entity", arrayOf(kind)).use {
            buildList { while (it.moveToNext()) add(SyncRecord.parseFrom(it.getBlob(0))) }
        }

    fun record(kind: String, entity: String): SyncRecord? =
        db.rawQuery("SELECT record FROM projection WHERE kind=? AND entity=?", arrayOf(kind, entity)).use {
            if (it.moveToFirst()) SyncRecord.parseFrom(it.getBlob(0)) else null
        }

    // Membership for another user and ownership transfers cannot restore the viewer's access.
    private fun acceptGroup(room: String, record: SyncRecord, snapshot: Boolean): Boolean {
        val payload = record.payload
        val viewer = if (!snapshot) null else with(payload) {
            when {
                hasGroupCreated() && groupCreated.hasSnapshotViewer() -> groupCreated.snapshotViewer
                hasMembershipChanged() && membershipChanged.hasSnapshotViewer() -> membershipChanged.snapshotViewer
                hasOwnershipTransferred() && ownershipTransferred.hasSnapshotViewer() -> ownershipTransferred.snapshotViewer
                hasGroupDissolved() && groupDissolved.hasSnapshotViewer() -> groupDissolved.snapshotViewer
                else -> null
            }
        }
        val change = payload.membershipChanged.takeIf { payload.hasMembershipChanged() }
        val own = change != null && change.targetUserId.wireUuid() == user
        if (change != null) valid(change.actionValue in 1..2)
        val revision = when {
            viewer != null -> viewer.viewerMembershipRevision
            payload.hasGroupCreated() -> payload.groupCreated.membershipRevision
            payload.hasGroupDissolved() -> payload.groupDissolved.membershipRevision
            own -> checkNotNull(change).membershipRevision
            else -> null
        }
        val member = viewer?.viewerIsMember ?: (!payload.hasGroupDissolved() && change?.actionValue != 2)
        val source = (viewer?.viewerMembershipSourceEventId ?: record.sourceEventId).wireUuid().toString()
        db.rawQuery("SELECT revision,event,member FROM group_access WHERE room=?", arrayOf(room)).use {
            if (it.moveToFirst()) {
                val prior = it.getLong(0)
                if (revision == null) return it.getInt(2) != 0
                if (revision < prior) return false
                if (revision == prior) {
                    valid(it.getString(1) == source && (it.getInt(2) != 0) == member)
                    return member
                }
            }
        }
        if (revision == null) return true
        valid(revision > 0 && (!payload.hasGroupDissolved() || !member))
        db.execSQL("INSERT OR REPLACE INTO group_access VALUES(?,?,?,?)",
            arrayOf<Any>(room, revision, source, if (member) 1 else 0))
        access.update(room, revision, member)
        if (!member) {
            db.delete("projection", "kind IN ('group_title','room','conversation_state','room_head') AND entity=?", arrayOf(room))
            db.delete("conversation_confirmed", "room=?", arrayOf(room.lowercase()))
        }
        return member
    }

    private fun project(record: SyncRecord, snapshot: Boolean = false) {
        val key = record.key()
        if (record.payload.hasRoomHead()) {
            val next = record.payload.roomHead
            // A head is a recovery hint, never an access grant. Ignore late events after removal.
            db.rawQuery("SELECT revision,member FROM group_access WHERE room=?", arrayOf(key.entity)).use {
                if (it.moveToFirst() && (it.getInt(1) == 0 || next.membershipRevision < it.getLong(0))) return
            }
            val prior = record(key.kind, key.entity)?.payload?.roomHead
            if (prior != null) {
                if (next.roomSequence < prior.roomSequence) return
                if (next.roomSequence == prior.roomSequence) {
                    valid(next.membershipRevision == prior.membershipRevision)
                    return
                }
                valid(next.membershipRevision >= prior.membershipRevision)
            }
        }
        if (record.payload.hasTimelineActivity()) saveNotice(record)
        if (key.kind == "room" && !acceptGroup(key.entity, record, snapshot)) return
        if (record.payload.hasConversationState()) {
            val next = record.payload.conversationState
            val previous = record(key.kind, key.entity)?.payload?.conversationState
            if (previous != null && previous.revision >= next.revision) {
                if (previous.revision == next.revision) valid(previous == next)
                return
            }
            val room = next.roomId.wireUuid().toString()
            db.rawQuery("SELECT pinned,archived,muted FROM conversation_confirmed WHERE room=? AND revision=?",
                arrayOf(room, next.revision.toString())).use {
                if (it.moveToFirst()) valid((it.getInt(0) != 0) == next.isPinned &&
                    (it.getInt(1) != 0) == next.isArchived && it.getLong(2) == next.muteUntilMs)
            }
            db.delete("conversation_confirmed", "room=? AND revision<=?", arrayOf(room, next.revision.toString()))
        }
        record.payload.privacy()?.let { next ->
            val previous = record(key.kind, key.entity)?.payload?.privacy()
            if (previous != null && previous.revision >= next.revision) {
                if (previous.revision == next.revision) valid(previous == next)
                return
            }
            savePreference(PreferenceSnapshot(user, next.revision, next.setting))
        }
        if (record.payload.hasDirectSendingCapability()) {
            val next = record.payload.directSendingCapability
            val old = record(key.kind, key.entity)?.payload?.directSendingCapability
            if (old != null && old.stateVersion >= next.stateVersion) {
                if (old.stateVersion == next.stateVersion)
                    valid(old.canSend == next.canSend && old.updatedAtMs == next.updatedAtMs)
                return
            }
        }
        if (record.payload.hasProfileInvalidation()) {
            val next = record.payload.profileInvalidation
            val old = record(key.kind, key.entity)?.payload?.profileInvalidation
            if (old != null && old.minimumProfileRevision > next.minimumProfileRevision) return
        }
        if (record.payload.hasDirectReadReceipt()) {
            val next = record.payload.directReadReceipt
            next.readerUserId.wireUuid()
            valid((next.isVisible || next.readThroughRoomSequence == 0L) && next.readThroughRoomSequence >= 0 &&
                next.readerPreferenceRevision >= 0 && next.viewerPreferenceRevision >= 0)
            val old = record(key.kind, key.entity)?.payload?.directReadReceipt
            if (old != null) {
                valid(old.readerUserId == next.readerUserId)
                val reader = next.readerPreferenceRevision.compareTo(old.readerPreferenceRevision)
                val viewer = next.viewerPreferenceRevision.compareTo(old.viewerPreferenceRevision)
                valid(reader * viewer >= 0)
                if (reader < 0 || viewer < 0) return
                if (reader == 0 && viewer == 0) {
                    valid(old.isVisible == next.isVisible)
                    if (next.readThroughRoomSequence < old.readThroughRoomSequence ||
                        (next.readThroughRoomSequence == old.readThroughRoomSequence && next.recordedAtMs <= old.recordedAtMs)) return
                }
            }
        }
        // Joining from an invitation can start with membershipChanged, without groupCreated.
        // Keep the most recent nonempty title even if a later sparse delta replaces the room.
        if (record.payload.groupTitle() != null) {
            db.execSQL("INSERT OR REPLACE INTO projection VALUES('group_title',?,?)", arrayOf(key.entity, record.toByteArray()))
        } else if (record.payload.hasGroupDissolved()) {
            db.delete("projection", "kind='group_title' AND entity=?", arrayOf(key.entity))
        }
        if (record.removed()) {
            db.delete("projection", "kind=? AND entity=?", arrayOf(key.kind, key.entity))
        } else {
            db.execSQL("INSERT OR REPLACE INTO projection VALUES(?,?,?)", arrayOf(key.kind, key.entity, record.toByteArray()))
        }
    }

    fun applyBatch(batch: SyncBatch, onGroupCommit: () -> Unit): SyncAck? {
        val groups = batch.recordsList.any {
            with(it.payload) { hasGroupCreated() || hasMembershipChanged() || hasGroupDissolved() || hasOwnershipTransferred() }
        }
        if (groups) access.attach()
        return commitBatch(batch, groups).also { if (groups) onGroupCommit() }
    }

    private fun commitBatch(batch: SyncBatch, groups: Boolean): SyncAck? = transaction {
        if (groups) access.begin()
        val before = position()
        valid(batch.generation > 0 && batch.generation == before.generation && batch.capabilityProfile == "base" &&
            batch.nextSyncToken.isNotBlank() && batch.syncReceipt.isNotBlank() && batch.recordsCount <= 500)
        var applied = before.applied
        var previous = 0L
        for (record in batch.recordsList) {
            val seq = record.userSyncSequence
            valid(seq > previous)
            previous = seq
            if (seq <= applied) {
                db.rawQuery("SELECT record FROM events WHERE seq=?", arrayOf(seq.toString())).use {
                    valid(it.moveToFirst() && SyncRecord.parseFrom(it.getBlob(0)) == record)
                }
                continue
            }
            valid(seq == applied + 1)
            project(record)
            db.execSQL("INSERT INTO events VALUES(?,?)", arrayOf(seq, record.toByteArray()))
            applied = seq
        }
        valid(!batch.hasMore || applied > before.applied)
        val pending = applied > before.acknowledged
        valid(!pending || previous == 0L || previous == applied)
        db.execSQL("UPDATE cursor SET applied=?,token=?,receipt=?", arrayOf<Any>(applied,
            batch.nextSyncToken, if (pending) batch.syncReceipt else ""))
        if (!pending) null else SyncAck.newBuilder().setGeneration(batch.generation)
            .setHighestContiguousSequence(applied).setSyncReceipt(batch.syncReceipt).build()
    }

    fun confirm(ack: SyncAck) {
        db.compileStatement("UPDATE cursor SET ack=applied,receipt='' WHERE gen=? AND applied=? AND receipt=?").use {
            it.bindLong(1, ack.generation)
            it.bindLong(2, ack.highestContiguousSequence)
            it.bindString(3, ack.syncReceipt)
            valid(it.executeUpdateDelete() == 1)
        }
    }

    fun reset(): ResetRequired? = db.rawQuery("SELECT request FROM reset", null).use {
        if (it.moveToFirst()) ResetRequired.parseFrom(it.getBlob(0)) else null
    }

    fun beginReset(request: ResetRequired) {
        request.snapshotId.wireUuid()
        valid(request.generation >= position().generation && request.baseUserSyncSequence >= 0 && request.expiresAtMs > 0)
        db.execSQL("INSERT INTO reset(id,request) VALUES(1,?)", arrayOf(request.toByteArray()))
    }

    private fun clearReset() {
        db.delete("pages", null, null)
        db.delete("reset", null, null)
    }

    suspend fun completeReset(transport: Exchange) {
        val reset = checkNotNull(reset())
        try {
            val persisted = db.rawQuery("SELECT manifest FROM reset", null).use {
                check(it.moveToFirst())
                if (it.isNull(0)) null else SnapshotManifest.parseFrom(it.getBlob(0))
            }
            val manifest = persisted ?: run {
                val request = SyncSnapshot.newBuilder().setSnapshotId(reset.snapshotId).setGeneration(reset.generation)
                val result = transport.request(Envelope.newBuilder().setSyncSnapshot(request).build(), BodyCase.SNAPSHOT_MANIFEST, null)
                result.snapshotManifest.also {
                    it.validateFor(reset)
                    db.execSQL("UPDATE reset SET manifest=?", arrayOf(it.toByteArray()))
                }
            }
            importSnapshot(manifest, transport)
        } catch (failure: ServerFailure) {
            if (!failure.retryable && failure.code == "RESET_REQUIRED") transaction { clearReset() }
            throw failure
        }
    }

    private suspend fun importSnapshot(manifest: SnapshotManifest, transport: Exchange) {
        var hash = manifest.seed()
        var last: ProjectionKey? = null
        var items = 0L
        var bytes = 0L
        val context = kotlinx.coroutines.currentCoroutineContext()
        for (index in 0 until manifest.pageCount) {
            context.ensureActive()
            val cached = page(index)
            val next = cached ?: run {
                val pull = SnapshotPagePull.newBuilder().setSnapshotId(manifest.snapshotId)
                    .setGeneration(manifest.generation).setRootDigest(manifest.rootDigest).setPageIndex(index)
                transport.request(Envelope.newBuilder().setSnapshotPagePull(pull).build(), BodyCase.SNAPSHOT_PAGE, null).snapshotPage
            }
            val verified = next.verify(manifest, index, hash, last)
            hash = verified.hash
            last = verified.last
            items += next.itemCount
            bytes += next.payload.size()
            valid(items <= manifest.totalItems && bytes <= manifest.totalBytes)
            if (cached == null) db.execSQL("INSERT INTO pages VALUES(?,?)", arrayOf(index, next.toByteArray()))
        }
        if (items != manifest.totalItems || bytes != manifest.totalBytes || hash != manifest.rootDigest.hex()) {
            db.delete("pages", null, null)
            throw InvalidFrame("Snapshot digest or totals mismatch")
        }
        context.ensureActive()
        val ack = SnapshotAck.newBuilder().setSnapshotId(manifest.snapshotId).setGeneration(manifest.generation)
            .setBaseUserSyncSequence(manifest.baseUserSyncSequence).setSnapshotReceipt(manifest.syncReceipt)
        valid(transport.request(Envelope.newBuilder().setSnapshotAck(ack).build(), BodyCase.ACKNOWLEDGED, null).hasAcknowledged())
        access.attach()
        transaction {
            access.begin()
            db.delete("events", null, null)
            // Upgrade pre-cache installations before replacing their original projection.
            PreferenceKind.entries.mapNotNull(::preference).forEach { savePreference(it) }
            db.delete("projection", null, null)
            db.delete("timeline_notices", null, null)
            db.delete("group_access", null, null)
            var digest = manifest.seed()
            var key: ProjectionKey? = null
            for (index in 0 until manifest.pageCount) {
                context.ensureActive()
                val verified = checkNotNull(page(index)).verify(manifest, index, digest, key)
                verified.records.forEach { project(it, snapshot = true) }
                digest = verified.hash
                key = verified.last
            }
            valid(digest == hash)
            access.removeMissingFromSnapshot()
            db.execSQL("UPDATE cursor SET gen=?,applied=?,ack=?,token=?,receipt=''", arrayOf<Any>(
                manifest.generation, manifest.baseUserSyncSequence, manifest.baseUserSyncSequence, manifest.nextSyncToken))
            clearReset()
        }
    }

    private fun page(index: Int) = db.rawQuery("SELECT page FROM pages WHERE idx=?", arrayOf(index.toString())).use {
        if (it.moveToFirst()) SnapshotPage.parseFrom(it.getBlob(0)) else null
    }
}
