package com.composeim.client

import android.content.Context
import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit

data class Conversation(val entry: DirectoryEntry, val status: ConversationStatus, val details: ConversationDetails)
data class Inbox(
    val online: Boolean = false,
    val rooms: List<Conversation> = emptyList(),
    val activeRoom: UUID? = null,
    val messages: List<RoomMessage> = emptyList(),
    val pending: List<QueuedMessage> = emptyList(),
    val coverage: RoomCoverage? = null,
    val position: SyncPosition? = null,
    val failed: List<FailedMessage> = emptyList(),
    val revokedGroups: Set<UUID> = emptySet(),
)

/** One instance and one run job per signed-in account. Screens only observe the shared state. */
class MessagingClient(context: Context, private val client: AccountClient, private val identity: Identity) {
    val history = RoomHistory(context, identity)
    suspend fun withdraw(command: Mutation, recover: Boolean = false): MutationResult {
        require(command.actor == identity.user && command.change == MessageChange.Withdraw)
        val api = client.mutations(identity)
        if (recover) {
            check(command in history.pendingWithdrawals(command.room))
        } else {
            check(history.stageWithdrawal(command) { client.identity.value == identity })
        }
        val result = if (recover) api.recover(command, closeIfAbsent = true) else api.submit(command)
        history.resolveWithdrawal(command, result)
        return result
    }

    suspend fun saveEdit(room: UUID, edit: SavedMessageEdit) =
        history.saveEdit(room, edit) { client.identity.value == identity }

    private val personal = PersonalSync(context.noBackupFilesDir, identity, history::requestIndexUpdate)
    private val outbox = MessageOutbox(context, identity)
    val attachmentCopies = AttachmentCopies(outbox,
        checkActive = { check(client.identity.value == identity) },
        checkTarget = ::checkSending,
        request = { path, body -> client.importResource(identity, path, body) },
        onQueued = { refresh() })
    private val edits = client.conversationEdits(identity)
    private val editPublication = Mutex()
    private val queuedEdits = MutableStateFlow<Map<UUID, ConversationChange>>(emptyMap())
    val pendingConversations = queuedEdits.asStateFlow()
    private val publication = Mutex()
    private val reads = java.util.concurrent.ConcurrentHashMap<UUID, Long>()
    private val selection = MutableStateFlow<UUID?>(null)
    private val personalDirty = java.util.concurrent.atomic.AtomicBoolean(true)
    private val refresh = Channel<Unit>(Channel.CONFLATED)
    @Volatile private var activeSession: RealtimeSession? = null
    val profileHints = ProfileHints(identity)
    val activity = RoomActivity(identity)
    val calls = DirectCalls(identity) { checkNotNull(activeSession) }
    private val confirmed = MutableStateFlow<List<PreferenceSnapshot>>(emptyList())
    val preferences = confirmed.asStateFlow()
    private val current = MutableStateFlow(Inbox())
    val state = current.asStateFlow()
    private val updates = MutableSharedFlow<Pair<UUID, Delivery>>(extraBufferCapacity = 32)
    val deliveries = updates.asSharedFlow()

    fun open(room: UUID?) {
        selection.value = room
        refresh.trySend(Unit)
    }

    fun markVisible(room: UUID, sequence: Long) {
        require(sequence > 0)
        if (selection.value != room) return
        reads.merge(room, sequence, ::maxOf)
        refresh.trySend(Unit)
    }

    suspend fun readers(room: UUID, message: UUID, cursor: String? = null): ReaderPage {
        check(client.identity.value == identity && selection.value == room)
        return checkNotNull(activeSession).readers(room, message, cursor)
    }

    /** Only the first page is needed to authorize menu entries in a large group. */
    suspend fun permissions(room: UUID, minMembership: Long = 0, minPolicy: Long = 0): Set<GroupPermission> =
        currentPermissions(room, minMembership, minPolicy).orEmpty()

    /** A stale snapshot is unknown. A confirmed empty policy explicitly denies every action. */
    suspend fun currentPermissions(room: UUID, minMembership: Long, minPolicy: Long): Set<GroupPermission>? {
        check(client.identity.value == identity && selection.value == room)
        val session = checkNotNull(activeSession)
        val request = ListRoomMembers.newBuilder().setRoomId(room.wireBytes()).setPageSize(1)
        val page = session.request(Envelope.newBuilder().setListRoomMembers(request).build(),
            BodyCase.ROOM_MEMBERS_PAGE).roomMembersPage
        valid(page.roomId.wireUuid() == room && page.membersCount <= 1 && page.actorRoleValue in 1..3)
        val policy = session.groupPolicy(room)
        if (page.membershipRevision != policy.membership || policy.membership < minMembership ||
            policy.revision < minPolicy || activeSession !== session || selection.value != room)
            return null
        val role = MemberRole.entries[page.actorRoleValue - 1]
        val grants = if (role == MemberRole.OWNER) GroupPermission.entries.toSet() else policy.permissions.getValue(role)
        val restricted = GroupPermission.SEND_MESSAGES !in grants
        publication.withLock {
            if (client.identity.value != identity || activeSession !== session || selection.value != room) return null
            if (!history.recordGroupSending(room, policy.membership, policy.revision, restricted)) return null
            current.update { inbox ->
                inbox.copy(rooms = inbox.rooms.map { row ->
                    if (row.entry.room != room || row.entry.kind != ConversationKind.GROUP ||
                        row.details.groupRoleRestricted == restricted) row
                    else row.copy(details = row.details.copy(groupRoleRestricted = restricted))
                })
            }
        }
        return grants
    }

    /** Only publish controls when roster and permissions describe the same membership and connection. */
    suspend fun groupManagement(room: UUID): Pair<GroupRoster, GroupPolicy> {
        check(client.identity.value == identity && selection.value == room)
        val session = activeSession ?: throw java.io.IOException("Gateway disconnected")
        val roster = client.groups(identity).members(session, room)
        val policy = session.groupPolicy(room)
        if (activeSession !== session || selection.value != room || policy.membership != roster.revision)
            throw java.io.IOException("Group changed during loading")
        return roster to policy
    }

    suspend fun policy(room: UUID): GroupPolicy {
        check(client.identity.value == identity && selection.value == room)
        return checkNotNull(activeSession).groupPolicy(room)
    }

    suspend fun roster(room: UUID): GroupRoster {
        check(client.identity.value == identity)
        return client.groups(identity).members(checkNotNull(activeSession), room)
    }

    private suspend fun publishEdits() = editPublication.withLock {
        val rows = edits.pending()
        if (client.identity.value == identity) queuedEdits.value = rows.associateBy { it.room }
    }

    suspend fun change(command: ConversationChange): Boolean {
        check(client.identity.value == identity)
        val first = edits.enqueue(command)
        publishEdits()
        return executeConversation(command, retry = !first)
    }

    suspend fun resumeConversation(command: ConversationChange): Boolean {
        check(client.identity.value == identity)
        return executeConversation(command, retry = true)
    }

    private suspend fun executeConversation(command: ConversationChange, retry: Boolean): Boolean {
        try {
            val applied = edits.execute(command, activeSession, retry)
            publishEdits()
            return applied
        } finally { refresh() }
    }

    /** A directory entry can precede local message history. Only a real timeline page
     * may populate the chat, even if the file metadata is already available. */
    suspend fun resolveFile(entry: ChatFile): Boolean {
        require(entry.sequence > 0)
        val before = if (entry.sequence == Long.MAX_VALUE) null else entry.sequence + 1
        suspend fun local() = history.messages(entry.room, before, 1).firstOrNull()?.takeIf {
            it.id == entry.message && it.sequence == entry.sequence
        }
        val existing = local()
        if (existing != null) return !existing.withdrawn && entry.media in existing.media
        val session = activeSession ?: throw java.io.IOException("Gateway disconnected")
        history.loadTail(session, entry.room, before ?: 0, 1)
        if (session !== activeSession) return false
        refresh()
        val row = local() ?: return false
        return !row.withdrawn && entry.media in row.media
    }

    fun refresh() {
        personalDirty.set(true)
        refresh.trySend(Unit)
    }

    private fun checkSending(room: UUID) {
        val inbox = current.value
        check(room !in inbox.revokedGroups && inbox.rooms.none { it.entry.room == room && !it.details.allowsSending })
    }

    suspend fun send(room: UUID, text: String, media: List<UUID> = emptyList(), reply: UUID? = null, spans: List<TextSpan> = emptyList(),
        mentions: List<MentionTarget> = emptyList(), draftVersion: UUID? = null): UUID {
        check(client.identity.value == identity)
        val item = publication.withLock {
            checkSending(room)
            val queued = outbox.enqueue(room, text, media, reply, spans, mentions, draftVersion)
            current.update { it.copy(pending = it.pending + queued) }
            queued
        }
        refresh.trySend(Unit)
        return item.clientId
    }

    suspend fun sendAttachment(command: AttachmentUpload, input: java.io.File, mentions: List<MentionTarget> = emptyList(), progress: (Long, Long) -> Unit) {
        check(client.identity.value == identity)
        checkSending(command.room)
        val frozen = mentions.checkedTargets()
        client.resources(identity).uploadFile(command, input, progress)
        publication.withLock {
            check(client.identity.value == identity)
            checkSending(command.room)
            outbox.stageAttachment(command, frozen)
            val pending = outbox.pending()
            current.update { it.copy(pending = pending) }
            refresh()
        }
    }

    /**
     * Uploads 1..10 attachments (with bounded concurrency) and enqueues ONE single
     * multi-media message aligned with iOS (`MessageCommandLimits.maxMediaAttachments`).
     */
    suspend fun sendAttachments(
        room: UUID,
        items: List<Pair<AttachmentUpload, java.io.File>>,
        text: String = "",
        reply: UUID? = null,
        spans: List<TextSpan> = emptyList(),
        mentions: List<MentionTarget> = emptyList(),
        draftVersion: UUID? = null,
        progress: (Long, Long) -> Unit = { _, _ -> },
    ): UUID {
        require(items.size in 1..10)
        require(items.all { it.first.room == room })
        check(client.identity.value == identity)
        checkSending(room)
        val frozen = mentions.checkedTargets()
        val resources = client.resources(identity)
        val totalBytes = items.sumOf { it.second.length().coerceAtLeast(1L) }.coerceAtLeast(1L)
        val perItemDone = LongArray(items.size)
        val progressGate = Any()
        val permits = Semaphore(3)
        coroutineScope {
            items.mapIndexed { index, (command, file) ->
                async {
                    permits.withPermit {
                        resources.uploadFile(command, file) { done, _ ->
                            val sum = synchronized(progressGate) {
                                perItemDone[index] = done.coerceAtLeast(0L)
                                perItemDone.sum()
                            }
                            progress(sum.coerceAtMost(totalBytes), totalBytes)
                        }
                        val sum = synchronized(progressGate) {
                            perItemDone[index] = file.length().coerceAtLeast(1L)
                            perItemDone.sum()
                        }
                        progress(sum.coerceAtMost(totalBytes), totalBytes)
                    }
                }
            }.awaitAll()
        }
        val queued = publication.withLock {
            check(client.identity.value == identity)
            checkSending(room)
            val entry = outbox.enqueue(
                room = room,
                text = text,
                media = items.map { it.first.media },
                reply = reply,
                spans = spans,
                mentions = frozen,
                draftVersion = draftVersion,
            )
            current.update { it.copy(pending = outbox.pending()) }
            refresh()
            entry
        }
        return queued.clientId
    }

    suspend fun resolveFailed(id: UUID, retry: Boolean) {
        check(client.identity.value == identity)
        publication.withLock {
            if (retry) {
                // A retry creates a new operation. A cold or stale caller must not consume
                // a rejection it has not observed, even if it still knows the old ID.
                val inbox = current.value
                val failed = inbox.failed.find { it.message.clientId == id } ?: return
                val room = failed.message.room
                checkSending(room)
                val row = checkNotNull(inbox.rooms.find { it.entry.room == room })
                check(row.status is ConversationStatus.Ready)
                check(history.withRoomControls(listOf(row)).single().details.allowsSending)
                check(client.identity.value == identity)
            }
            if (outbox.resolveFailed(id, retry)) {
                val pending = outbox.pending()
                val failed = outbox.failed()
                current.update { it.copy(pending = pending, failed = failed) }
                refresh()
            }
        }
    }

    /** Restore only previously visible rooms, scoped to the same user and device. */
    suspend fun restoreInbox() {
        check(client.identity.value == identity)
        publishEdits()
        confirmed.value = personal.preferences()
        val details = personal.conversationDetails()
        val directory = history.directory(details)
        val revoked = details.filterValues { it.groupRevoked }.keys.toSet()
        publication.withLock {
            val rooms = history.withRoomControls(directory)
            val pending = outbox.pending()
            val failed = outbox.failed()
            check(client.identity.value == identity)
            current.update { if (it.online) it else it.copy(rooms = rooms, pending = pending, failed = failed, revokedGroups = revoked) }
        }
    }

    private suspend fun publish(requested: UUID?, inbox: Inbox) {
        publication.withLock {
            val rooms = history.withRoomControls(inbox.rooms)
            val pending = outbox.pending()
            currentCoroutineContext().ensureActive()
            if (selection.value == requested && client.identity.value == identity) {
                current.value = inbox.copy(rooms = rooms, pending = pending, failed = outbox.failed())
            }
        }
    }

    suspend fun run(onNotification: suspend (Envelope) -> Unit = {}) = coroutineScope {
        check(client.identity.value == identity)
        val indexer = launch { history.maintainSearchIndex() }
        try {
            restoreInbox()
            client.maintainRealtime { session ->
                check(Identity(session.info.user, session.info.device) == identity)
                try {
                    activeSession = session
                    connected(session, onNotification)
                } finally {
                    activity.privacy(null)
                    activeSession = null
                    current.update { it.copy(online = false) }
                }
            }
        } finally {
            indexer.cancel()
            withContext(NonCancellable) { calls.reset() }
            if (client.identity.value != identity) {
                current.value = Inbox()
                confirmed.value = emptyList()
                queuedEdits.value = emptyMap()
            }
        }
    }

    private suspend fun connected(session: RealtimeSession, onNotification: suspend (Envelope) -> Unit) = coroutineScope {
        val directory = RoomDirectory(session)
        val epoch = directory.subscribe()
        calls.reconcile(session)
        val recovery = Channel<List<Conversation>>(Channel.CONFLATED)
        launch {
            recoverInactiveRooms(recovery, selection, history::roomCursors, personal::roomHeads) {
                history.recoverPage(session, it)
            }
        }
        launch { profileHints.run(session) }
        launch { activity.run(session, state) }
        launch {
            session.pushes.collect { notification ->
                when (notification.bodyCase) {
                    BodyCase.AUTHOR_PRESENTATION_DELTA -> profileHints.receive(notification.authorPresentationDelta)
                    BodyCase.ACCOUNT_ROOM_RESYNC_REQUIRED -> {
                        if (notification.accountRoomResyncRequired.connectionEpoch.wireUuid() == epoch) refresh.trySend(Unit)
                    }
                    BodyCase.GROUP_EVENT_AVAILABLE -> refresh.trySend(Unit)
                    BodyCase.SYNC_AVAILABLE, BodyCase.REALTIME_COVERAGE -> refresh()
                    BodyCase.TYPING_STATE_CHANGED, BodyCase.PRESENCE_CHANGED -> activity.receive(notification)
                    else -> { calls.receive(notification); onNotification(notification) }
                }
            }
        }
        var subscribed: UUID? = null
        var retry: Job? = null
        refresh()
        var position: SyncPosition? = null
        for (signal in refresh) {
            // Opening a room, viewing a message and receiving room events do not each need a
            // personal pull. Clear before IO so a notification during the pull schedules another.
            if (personalDirty.getAndSet(false) || position == null) {
                position = personal.synchronize(session)
                val values = personal.preferences()
                confirmed.value = values
                activity.privacy(personal.activityPolicy())
            }
            val details = personal.conversationDetails()
            val revoked = details.filterValues { it.groupRevoked }.keys.toSet()
            if (revoked.isNotEmpty()) {
                revoked.forEach { reads.remove(it) }
                current.update { old ->
                    val withdrawn = old.activeRoom in revoked
                    old.copy(rooms = old.rooms.filterNot { it.entry.room in revoked }, revokedGroups = revoked,
                        activeRoom = old.activeRoom.takeUnless { withdrawn },
                        messages = if (withdrawn) emptyList() else old.messages, coverage = old.coverage.takeUnless { withdrawn })
                }
            }
            var retryMillis: Long? = null
            for (item in outbox.pending()) {
                val result = outbox.deliver(session, item)
                updates.emit(item.clientId to result)
                if (result is Delivery.Deferred) {
                    retryMillis = (result.retryAfterMillis ?: 1000L).coerceAtLeast(1000)
                    break
                }
            }
            val entries = directory.list().filterNot { it.room in revoked }
            for ((room, sequence) in reads) {
                if (selection.value == room) {
                    // A reverse page can be displayed before forward synchronization
                    // closes its gaps. Keep the observed sequence until it is covered.
                    if (sequence > history.coverage(room).through) continue
                    val kind = entries.firstOrNull { it.room == room }?.kind
                    if (kind != null && personal.allowsReadReceipt(kind)) history.markRead(session, room, sequence)
                }
                reads.remove(room, sequence)
            }
            val statuses = directory.status(entries)
            val rows = entries.map { Conversation(it, statuses.getValue(it.room), details[it.room] ?: ConversationDetails()) }
                .sortedWith(compareByDescending<Conversation> { it.details.pinned }
                    .thenByDescending { (it.status as? ConversationStatus.Ready)?.preview?.createdAtMillis ?: 0L })
            // Room controls have their own projection and do not change directory persistence.
            val previous = current.value.rooms
            if (rows.size != previous.size || rows.indices.any { i ->
                    rows[i].entry != previous[i].entry || rows[i].status != previous[i].status
                }) history.saveDirectory(rows)
            val requested = selection.value
            val target = requested?.takeIf { statuses[it] is ConversationStatus.Ready }
            if (target != subscribed) {
                subscribed?.let {
                    val stop = GroupEventUnsubscribe.newBuilder().setRoomId(it.wireBytes())
                    session.request(Envelope.newBuilder().setGroupEventUnsubscribe(stop).build(), BodyCase.ACKNOWLEDGED)
                }
                if (target != null) {
                    val tail = try {
                        history.loadTail(session, target)
                    } catch (failure: ServerFailure) {
                        // Keep the authenticated connection when only the reverse query is unavailable.
                        // Forward sync checks the same membership and commits only contiguous coverage.
                        val unsupported = failure.code == "INVALID_ARGUMENT" && !failure.retryable
                        if (!unsupported && failure.code != "UNAVAILABLE") throw failure
                        null
                    }
                    val pulled = tail ?: run {
                        history.synchronize(session, target)
                        history.coverage(target)
                    }
                    // A control change can force the gateway to rebuild a subscription.
                    // Publish the authorized pull before a retry disconnects this session.
                    val recent = history.messages(target)
                    publish(target, Inbox(true, rows, target, recent, coverage = pulled, position = position, revokedGroups = revoked))
                    val start = GroupEventSubscribe.newBuilder().setRoomId(target.wireBytes()).setAfterRoomSequence(pulled.through)
                    val response = session.request(Envelope.newBuilder().setGroupEventSubscribe(start).build(),
                        BodyCase.GROUP_EVENT_SUBSCRIBED).groupEventSubscribed
                    valid(response.roomId.wireUuid() == target && response.highWatermark >= 0)
                }
                subscribed = target
            }
            val messages = if (target == null) emptyList() else {
                history.synchronize(session, target)
                history.messages(target)
            }
            val coverage = target?.let { history.coverage(it) }
            publish(requested, Inbox(true, rows, target, messages, coverage = coverage, position = position, revokedGroups = revoked))
            recovery.trySend(rows)
            if (target != null && coverage != null && selection.value == target) {
                val observed = reads[target]
                if (observed != null && observed <= coverage.through) refresh.trySend(Unit)
            }
            val wait = statuses.values.filterIsInstance<ConversationStatus.Retry>()
                .maxOfOrNull { it.afterSeconds.coerceAtLeast(1) * 1000L }
            retry?.cancel()
            val delayMillis = listOfNotNull(wait, retryMillis).minOrNull()
            if (delayMillis != null) retry = launch {
                delay(delayMillis)
                refresh.trySend(Unit)
            }
        }
    }
}
