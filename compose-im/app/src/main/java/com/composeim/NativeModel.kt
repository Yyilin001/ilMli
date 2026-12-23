package com.composeim

import android.app.Application
import android.content.Context
import com.composeim.media.displayImage
import com.composeim.media.DisplayImage
import com.composeim.media.ImImagePipeline
import com.composeim.media.imagePreviews
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.net.URL
import java.util.UUID
import kotlinx.collections.immutable.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit

internal fun SendRejection.explanation() = when (this) {
    SendRejection.EXPIRED -> "发送超时"
    SendRejection.PERMISSION_DENIED -> "没有发送权限"
    SendRejection.ROOM_NOT_FOUND -> "会话不存在"
    SendRejection.INVALID_CONTENT -> "消息内容无效"
    SendRejection.DIRECT_POLICY_DENIED -> "当前无法向对方发送消息"
    SendRejection.CLOSED -> "发送已取消"
}

internal data class FriendCandidate(val viewer: Identity, val lookup: PublicLookup, val baseline: ContactState)
internal data class ContactRow(val id: UUID, val status: RelationshipStatus, val display: ProfileResult.Visible?)
private fun List<ContactRow>.byContactName() = map { it to it.display?.name }
    .sortedBy { it.second }.map { it.first }.toPersistentList()

internal data class SeenBy(val message: UUID, val users: ImmutableList<UUID>, val next: String?)
internal data class GroupAccess(val entry: DirectoryEntry, val policyRevision: Long, val membership: Long)

internal fun ClientState.groupAccess(room: UUID): GroupAccess? {
    if (!online || selected != room) return null
    val conversation = rooms.firstOrNull { it.entry.room == room } ?: return null
    if (conversation.entry.kind != ConversationKind.GROUP || conversation.status !is ConversationStatus.Ready) return null
    return GroupAccess(conversation.entry, board.policyRevision, maxOf(conversation.entry.membership, board.membershipRevision))
}

// The roster and policy are separate reads. Retry a torn snapshot, never an explicit denial.
internal suspend fun resolveGroupPermissions(
    current: () -> Boolean,
    read: suspend () -> Set<GroupPermission>?
): Set<GroupPermission> {
    for (retry in 0..2) {
        if (retry > 0) delay(500L * retry)
        if (!current()) break
        val permissions = try {
            read()
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) { null }
        if (!current()) break
        if (permissions != null) return permissions
    }
    return emptySet()
}

internal enum class MemberPanel { WAITING, LOADING, FAILED, READY }
internal data class ClientState(
    val messageEdit: MessageEditDraft? = null,
    val withdrawals: ImmutableList<Mutation> = persistentListOf(),
    val savedEdits: ImmutableList<SavedMessageEdit> = persistentListOf(),
    val heard: ImmutableSet<UUID> = persistentSetOf(),
    val stickers: ImmutableList<Sticker> = persistentListOf(),
    val memberPanel: MemberPanel? = null,
    val invitations: InvitationState = InvitationState(),
    val incomingContact: String? = null,
    val policy: GroupPolicy? = null, val board: GroupBoard = GroupBoard(),
    val groupConfirmation: GroupCommand? = null, val pendingGroup: GroupCommand? = null,
    val readers: SeenBy? = null,
    val security: SecurityAction? = null, val securityFeedback: String? = null, val uncertain: Boolean = false,
    val avatarVersion: Long = 0, val savingAvatar: UUID? = null,
    val savingPhoto: Boolean = false,
    val remoteEnabled: Boolean = false,
    val pushStatus: PushStatus = PushStatus.UNCONFIGURED,
    val alertsEnabled: Boolean = false,
    val activity: ActivityHint = ActivityHint(),
    val call: DirectCall? = null, val ticket: MediaTicket? = null,
    val position: SyncPosition? = null, val anchor: UUID? = null, val canLoad: Boolean = false,
    val historyIncomplete: Boolean = false, val readingOffset: Int? = null,
    val activeDownloads: PersistentSet<UUID> = persistentSetOf(),
    val activeUploads: PersistentSet<UUID> = persistentSetOf(),
    val attachment: String? = null,
    val starting: Boolean = true, val sessionRejected: Boolean = false, val busy: Boolean = false, val notice: String? = null,
    val id: Identity? = null, val profile: Profile? = null, val online: Boolean = false,
    val roomSections: RoomSections = RoomSections.Empty,
    val blocked: ImmutableMap<UUID, String?> = persistentMapOf(),
    val copies: ImmutableList<AttachmentCopy> = persistentListOf(),
    val forwards: ImmutableList<ForwardPlan> = persistentListOf(),
    val forwardProgress: ImmutableMap<UUID, ForwardProgress> = persistentMapOf(),
    val unresolved: ImmutableList<ContactCommand> = persistentListOf(),
    val nameEditor: NameEditor? = null, val nickname: NicknameSnapshot? = null, val roster: GroupRoster? = null,
    val people: ImmutableList<ContactRow> = persistentListOf(),
    val loadingContacts: Boolean = false,
    val incompleteContacts: Boolean = false,
    val notices: ImmutableList<TimelineNotice> = persistentListOf(),
    val selected: UUID? = null, val messages: ImmutableList<RoomMessage> = persistentListOf(),
    val pendingConversations: ImmutableMap<UUID, ConversationChange> = persistentMapOf(),
    val savingConversations: ImmutableSet<UUID> = persistentSetOf(),
    val failedByRoom: ImmutableMap<UUID, Int> = persistentMapOf(),
    val failed: ImmutableList<FailedMessage> = persistentListOf(),
    val queued: ImmutableList<QueuedMessage> = persistentListOf(),
    val devicesBusy: Boolean = false, val pendingRevocation: DeviceRevocation? = null,
    val devices: ImmutableList<DeviceSession> = persistentListOf(),
    val removingFavorites: ImmutableSet<UUID> = persistentSetOf(),
    val pendingFavorites: ImmutableList<PendingFavorite> = persistentListOf(),
    val savedNext: FavoriteCursor? = null, val savedLoading: Boolean = false, val savedError: Boolean = false,
    val saved: ImmutableList<Favorite> = persistentListOf(),
    val savedDetail: Favorite? = null, val savedLoaded: Boolean = false,
    val savingPreferences: ImmutableSet<PreferenceKind> = persistentSetOf(),
    val pendingPreferences: ImmutableSet<PreferenceKind> = persistentSetOf(),
    val preferences: ImmutableList<PreferenceSnapshot> = persistentListOf(),
) {
    val rooms: ImmutableList<Conversation> get() = roomSections.all
    val sendingRestrictedInGroup: UUID?
        get() = selected?.takeIf { room ->
            board.memberMuteUntilMillis > 0 || rooms.any { it.entry.room == room && it.details.groupRoleRestricted }
        }
}

internal fun ClientState.favorite(target: UUID): Favorite? {
    if (target in removingFavorites) return null
    return saved.firstOrNull { it.id == target } ?: savedDetail?.takeIf { it.id == target }
}

internal fun configuredClient(app: Application): AccountClient? {
    if (BuildConfig.ACCOUNT_BASE.isBlank() || BuildConfig.GATEWAY_HOST.isBlank()) return null
    val origin = URL(BuildConfig.ACCOUNT_BASE)
    val localTrust = if (BuildConfig.DEBUG && BuildConfig.LOCAL_JOB_CA.isNotEmpty()) {
        check(origin.protocol == "https" && origin.host == "localhost" && BuildConfig.GATEWAY_HOST == "localhost")
        val bytes = java.util.Base64.getDecoder().decode(BuildConfig.LOCAL_JOB_CA)
        val ca = java.security.cert.CertificateFactory.getInstance("X.509").generateCertificate(bytes.inputStream())
        val store = java.security.KeyStore.getInstance(java.security.KeyStore.getDefaultType()).apply {
            load(null)
            setCertificateEntry("local-job", ca)
        }
        val managers = javax.net.ssl.TrustManagerFactory.getInstance(javax.net.ssl.TrustManagerFactory.getDefaultAlgorithm())
        managers.init(store)
        javax.net.ssl.SSLContext.getInstance("TLS").apply { init(null, managers.trustManagers, null) }.socketFactory
    } else null
    return AccountClient.create(app, origin, BuildConfig.GATEWAY_HOST, BuildConfig.GATEWAY_PORT, localTrust)
}

internal class NativeModel(
    app: Application,
    private val account: AccountClient?,
    private val background: Boolean = false,
    private val remotePush: RemotePushChannel? = app as? RemotePushChannel,
    private val task: SavedStateHandle? = null,
    mediaRoom: MediaRoomFactory = defaultMediaRoom,
) : AndroidViewModel(app) {
    val callMedia = CallMediaSession(mediaRoom)
    constructor(app: Application) : this(app, configuredClient(app), true)

    constructor(app: Application, task: SavedStateHandle) : this(app, configuredClient(app), true, task = task)

    private val state = MutableStateFlow(ClientState())
    private var pendingRoom: UUID? = null

    private fun discardTaskRoom() {
        task?.saveChat(null, null)
        if (pendingRoom != null) {
            pendingRoom = null
            state.update { it.copy(starting = false) }
        }
    }
    val ui = state.asStateFlow()
    val configured = account != null
    private var owner: Job? = null
    private var runtime: MessagingClient? = null
    var directProfiles: DirectProfiles? = null
        private set
    private var peopleJob: Job? = null
    private val downloading = mutableMapOf<UUID, Job>()
    private val uploading = mutableMapOf<UUID, Job>()
    private val sending = mutableSetOf<UUID>()
    private var limit = 50
    private var memory: ChatMemory? = null
    fun draft(room: UUID) = memory?.draft(room) ?: MessageDraft()
    fun hasDraft(room: UUID) = memory?.hasDraft(room) == true
    fun draft(room: UUID, draft: MessageDraft) {
        memory?.edit(room, draft) { write -> action { _, _, _ -> write() } }
    }

    fun leaveEditor(room: UUID, owner: Identity?) {
        if (state.value.id != owner) return
        flushMessageEdit(room)
        val book = memory ?: return
        val draft = book.draft(room)
        if (draft.field.composition != null) draft(room, draft.copy(field = draft.field.copy(composition = null)))
        action { _, _, _ -> book.flush(room) }
    }

    private var oldestVisible: Long? = null

    fun rememberPosition(room: UUID, value: ReadingPosition?, oldest: Long?) {
        if (state.value.selected == room && state.value.anchor == null) {
            oldestVisible = oldest
            action { _, _, _ -> memory?.rememberPosition(room, value) }
        }
    }
    private var loading: Job? = null

    private var alerts: MessageAlerts? = null
    private var openAlert: String? = null
    var creator: GroupCreator? = null
        private set
    var names: NameEditorController? = null
        private set
    var invitations: InvitationController? = null
        private set
    private var initialInvitation: InviteSecret? = null

    private var initialContact: String? = null

    fun openLink(value: String) {
        val handle = contactHandle(value) ?: return invitationLink(value)
        discardTaskRoom()
        initialInvitation = null
        if (state.value.id == null) initialContact = handle
        else state.update { it.copy(incomingContact = handle) }
    }

    fun consumeContact(handle: String) {
        state.update { if (it.incomingContact == handle) it.copy(incomingContact = null) else it }
    }

    fun invitationLink(value: String) {
        discardTaskRoom()
        val secret = try { InviteSecret.parse(value) } catch (_: IllegalArgumentException) {
            return notice("邀请链接格式不正确")
        }
        initialContact = null
        val active = invitations
        if (active == null) initialInvitation = secret else active.open(InviteScreen.Preview(secret))
    }

    fun notification(token: String?) {
        if (token.isNullOrEmpty()) return
        discardTaskRoom()
        openAlert = token
        routeAlert()
    }

    private fun routeAlert() {
        val token = openAlert ?: return
        if (!state.value.online) return
        val room = alerts?.target(token)
        val row = state.value.rooms.firstOrNull { it.entry.room == room }
        if (row?.status is ConversationStatus.Retry) return
        openAlert = null
        val destination = alerts?.consume(token) ?: return
        val ready = row?.status as? ConversationStatus.Ready ?: return
        if (ready.unreadCount > 0 && !row.details.archived && row.details.muteUntilMillis <= System.currentTimeMillis())
            open(destination, resumeReading = false)
    }

    fun remoteNotifications(enabled: Boolean) {
        if (remotePush == null) return
        alerts?.remoteEnabled = enabled
        state.update { it.copy(remoteEnabled = alerts?.remoteEnabled == true) }
        if (enabled && !state.value.remoteEnabled) notice("请在系统设置中允许通知")
    }

    fun notifications(enabled: Boolean) {
        alerts?.enabled = enabled
        state.update { it.copy(alertsEnabled = alerts?.enabled == true) }
        if (enabled && !state.value.alertsEnabled) notice("请在系统设置中允许通知")
    }

    private fun schedule(id: Identity) {
        if (background && state.value.id == id && !DeliveryJobs.schedule(getApplication(), id)) {
            notice("系统暂时无法安排后台发送，重新打开应用后将继续")
        }
    }

    private suspend fun resumePending(key: String): Boolean {
        val id = state.value.id ?: return state.value.starting
        if (DeliveryJobs.scope(id) != key) return false
        val saves = DownloadQueue(getApplication(), id).pending()
        val rooms = AttachmentDraft.resumable(getApplication(), id)
        val pending = MessageOutbox(getApplication(), id).pending().isNotEmpty()
        val plans = account?.forwarding(id)?.pending().orEmpty()
        val copies = runtime?.attachmentCopies?.pending().orEmpty()
        if (state.value.id != id) return false
        if (pending) runtime?.refresh()
        copies.filter { job -> state.value.copies.any { it.id == job.id } }.forEach { resumeCopy(it) }
        for (save in saves) if (save.room !in downloading) saveDocument(save, true) { _, _ -> }
        for (room in rooms) if (room !in uploading) upload(room, null, automatic = true) { _, _ -> }
        for (plan in plans) if (plan.operation !in forwarding && state.value.forwards.any { it.operation == plan.operation }) {
            resumeForward(plan)
        }
        return pending || copies.any { !it.paused } || saves.isNotEmpty() || downloading.isNotEmpty() || rooms.isNotEmpty() || uploading.isNotEmpty() || sending.isNotEmpty() || plans.isNotEmpty()
    }

    private fun start(client: AccountClient, id: Identity) {
        val feed = MessagingClient(getApplication(), client, id)
        runtime = feed
        val messages = MessageAlerts(getApplication(), id)
        messages.foreground = callMedia.foreground.value
        feed.activity.foreground(messages.foreground)
        alerts = messages
        state.update { it.copy(alertsEnabled = messages.enabled) }
        val scope = CoroutineScope(viewModelScope.coroutineContext + SupervisorJob(viewModelScope.coroutineContext.job))
        owner = scope.coroutineContext.job
        // Never block offline inbox access indefinitely while restoring a task.
        if (pendingRoom != null) scope.launch {
            delay(5000)
            if (pendingRoom != null) discardTaskRoom()
        }
        scope.launch {
            state.map { it.selected to it.board.memberMuteUntilMillis }.distinctUntilChanged()
                .collectLatest { (room, until) ->
                    if (room == null || until <= 0L) return@collectLatest
                    // A newer deadline or room selection cancels this wait.
                    while (true) {
                        val remaining = until - System.currentTimeMillis()
                        if (remaining <= 0) break
                        delay(remaining.coerceAtMost(60_000))
                    }
                    state.update {
                        if (it.selected == room && it.board.memberMuteUntilMillis == until)
                            it.copy(board = it.board.copy(memberMuteUntilMillis = 0))
                        else it
                    }
                }
        }
        scope.launch {
            state.map { snapshot -> snapshot.selected?.let(snapshot::groupAccess) }
                .distinctUntilChanged().collectLatest { access ->
                    if (access == null) return@collectLatest
                    readPermissions(feed, access)
                }
        }
        creator = GroupCreator(scope, client, id, feed, { open(it) }, ::notice)
        if (remotePush != null) {
            state.update { it.copy(remoteEnabled = messages.remoteEnabled, pushStatus = PushStatus.REGISTERING) }
            scope.launch {
                client.pushEndpoints(id).reconcile(remotePush, state.map { it.remoteEnabled }).collect { status ->
                    state.update { if (it.id == id) it.copy(pushStatus = status) else it }
                }
            }
        }
        directProfiles = DirectProfiles(scope, client.profiles(id), feed.profileHints)
        if (background) scope.launch { guarded {
            if (resumePending(DeliveryJobs.scope(id))) schedule(id)
        } }
        scope.launch {
            guarded {
                if (client.devices(id).pending() != null) retryRevocation()
            }
        }
        scope.launch {
            guarded {
                val queue = FavoriteOutbox(getApplication(), id)
                val pending = queue.pending().toPersistentList()
                val removing = queue.removals().toPersistentSet()
                state.update { it.copy(pendingFavorites = pending, removingFavorites = removing) }
                feed.state.map { it.online }.distinctUntilChanged().collect { online ->
                    if (online) retryFavorites()
                }
            }
        }
        val history = VoiceHistory(getApplication(), id)
        voiceHistory = history
        scope.launch {
            val heard = history.snapshot()
            state.update { if (it.heard.isEmpty()) it.copy(heard = heard) else it }
        }
        val library = StickerShelf(getApplication(), id, client.stickers(id))
        shelf = library
        scope.launch { library.maintainQuota(feed.history) }
        scope.launch {
            try { DownloadNetwork(getApplication(), id).prefetch(feed, client.resources(id), library) { needed ->
                if (background && state.value.id == id) {
                    if (needed) DeliveryJobs.schedule(getApplication(), id, cache = true)
                    else DeliveryJobs.clearCache(getApplication())
                }
            } }
            catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) { android.util.Log.w("Downloads", "Automatic downloads unavailable") }
        }
        scope.launch { library.items.collect { items -> state.update { it.copy(stickers = items) } } }
        scope.launch {
            feed.state.map { it.online to it.pending }.distinctUntilChanged().collect { (online, _) ->
                if (online && library.pending) syncStickers(library)
            }
        }
        scope.launch { syncStickers(library) }
        val editor = NameEditorController(client.nameEdits(id), scope, state) {
            feed.refresh()
            people()
        }
        names = editor
        scope.launch {
            feed.state.map { it.online }.distinctUntilChanged().collect { online ->
                if (online) guarded { editor.resume() }
            }
        }
        val controller = InvitationController(client.invitations(id), scope, feed::refresh, state)
        invitations = controller
        scope.launch { controller.state.collect { snapshot -> state.update { it.copy(invitations = snapshot) } } }
        controller.restore()
        initialInvitation?.let { controller.open(InviteScreen.Preview(it)) }
        initialInvitation = null
        scope.launch {
            guarded {
                val jobs = feed.attachmentCopies.pending()
                state.update { prior ->
                    prior.copy(copies = (prior.copies + jobs).distinctBy { it.id }.toPersistentList())
                }
                jobs.forEach { resumeCopy(it) }
            }
        }
        scope.launch {
            guarded {
                val pending = client.forwarding(id).pending().toPersistentList()
                state.update { it.copy(forwards = pending) }
                pending.forEach { resumeForward(it) }
            }
        }
        scope.launch {
            guarded {
                val admin = client.groupAdmin(id)
                for (command in admin.pending()) {
                    guarded {
                        if (admin.reconcile(command) != GroupResult.Pending) {
                            state.update { prior ->
                                if (prior.pendingGroup?.operation == command.operation) prior.copy(pendingGroup = null) else prior
                            }
                            feed.refresh()
                        }
                    }
                }
            }
        }
        scope.launch { feed.state.collect(messages::update) }
        scope.launch {
            feed.pendingConversations.collect { pending ->
                state.update { it.copy(pendingConversations = pending.toPersistentMap()) }
            }
        }
        scope.launch {
            feed.state.map { it.online }.distinctUntilChanged().collect { online ->
                if (online) feed.pendingConversations.value.values.forEach { saveConversation(it, retry = true) }
            }
        }
        scope.launch { feed.preferences.collect { mergePreferences(id, it) } }
        scope.launch {
            val api = client.preferences(id)
            feed.state.map { it.online }.distinctUntilChanged().collect { online ->
                guarded {
                    val pending = api.pending()
                    state.update { it.copy(pendingPreferences = pending.map { work -> work.change.setting.kind }.toPersistentSet()) }
                    if (online) pending.forEach { confirmPreference(it.change, submit = false) }
                }
            }
        }
        scope.launch { feed.activity.state.collect { hint -> state.update { it.copy(activity = hint) } } }
        scope.launch(Dispatchers.IO) {
            // Older builds saved the uploader's JPEG independently of the display authorization.
            java.io.File(getApplication<Application>().cacheDir, "own-${id.user}-${id.device}.jpg").delete()
        }
        scope.launch { guarded { state.updateProfile(client.profiles(id).own()) } }
        scope.launch {
            val personal = PersonalSync(getApplication(), id)
            feed.state.collectLatest { inbox ->
                // A notification can outlive this device's session. On cold launch, wait for
                // authenticated room access before exposing the restored inbox preview.
                if (!inbox.online && state.value.rooms.isEmpty() && openAlert?.let(messages::target) != null)
                    return@collectLatest
                if (state.value.selected in inbox.revokedGroups) {
                    open(null)
                    notice("你已不在该群聊中")
                }
                val sections = withContext(Dispatchers.Default) { RoomSections(inbox.rooms) }
                val active = state.value.selected
                val conversation = active?.let { id -> sections.all.firstOrNull { it.entry.room == id } }
                val status = conversation?.status
                val authorized = status is ConversationStatus.Ready
                // Directory and preview snapshots can straddle an incoming message.
                // Hide the rows during Retry, but keep the reader's anchor for the next snapshot.
                val resume = if (active != null && status is ConversationStatus.Retry && state.value.anchor == null)
                    memory?.position(active) else null
                // A moving tail must not evict the visible part of the previous page.
                // Read fresh rows so edits and withdrawals still reach the reader.
                val keepThrough = oldestVisible.takeIf { state.value.anchor == null }
                val rows = when {
                    active == null || !authorized -> persistentListOf()
                    // A cached page can still contain the anchor at its old index. Wait for the
                    // active subscription before resolving it against the new tail.
                    inbox.online && active != inbox.activeRoom && state.value.anchor != null -> persistentListOf()
                    active == inbox.activeRoom && limit == 50 &&
                        (keepThrough == null || inbox.messages.lastOrNull()?.sequence?.let { it <= keepThrough } == true) ->
                        inbox.messages.toPersistentList()
                    else -> feed.history.pages(active, limit, keepThrough)
                }
                val group = authorized && conversation.entry.kind == ConversationKind.GROUP
                val notices = if (authorized && !group && active != null)
                    personal.timelineNotices(active).toPersistentList() else persistentListOf()
                val board = if (group && active != null) feed.history.board(active) else GroupBoard()
                val failedByRoom = inbox.failed.groupingBy { it.message.room }.eachCount().toPersistentMap()
                val queued = inbox.pending.filter { it.room == active }.toPersistentList()
                state.update { prior ->
                    val shared = prior.copy(failedByRoom = failedByRoom, position = inbox.position, online = inbox.online, roomSections = sections,
                        board = if (active == prior.selected) board else prior.board)
                    if (active == prior.selected) shared.copy(
                        notices = notices, anchor = prior.anchor ?: resume?.message, readingOffset = prior.readingOffset ?: resume?.offset,
                        roster = prior.roster.takeIf { group }, policy = prior.policy.takeIf { group },
                        groupConfirmation = prior.groupConfirmation?.takeIf { command ->
                            group && inbox.online && prior.groupAccess(command.room) == shared.groupAccess(command.room)
                        },
                        pendingGroup = prior.pendingGroup.takeIf { group },
                        withdrawals = if (prior.withdrawals.isEmpty()) prior.withdrawals else
                            prior.withdrawals.filterNot { op -> rows.any { it.id == op.message && it.withdrawn } }.toPersistentList(),
                        savedEdits = if (prior.savedEdits.isEmpty()) prior.savedEdits else
                            prior.savedEdits.filterNot { edit -> rows.any { it.id == edit.message && it.withdrawn } }.toPersistentList(),
                        messageEdit = prior.messageEdit?.takeUnless { draft ->
                            rows.any { it.id == draft.message && it.withdrawn }
                        },
                        historyIncomplete = authorized && (prior.historyIncomplete ||
                            (inbox.activeRoom == active && inbox.coverage?.historyIncomplete == true)),
                        canLoad = rows.size >= limit && rows.size % 50 == 0, messages = rows, queued = queued,
                        failed = inbox.failed.filter { it.message.room == active }.toPersistentList())
                    else shared
                }
                pendingRoom?.takeIf { inbox.online }?.let { room ->
                    val access = inbox.rooms.firstOrNull { it.entry.room == room }?.status
                    when (access) {
                        is ConversationStatus.Ready -> open(room)
                        is ConversationStatus.Retry -> Unit
                        else -> discardTaskRoom()
                    }
                }
                routeAlert()
            }
        }
        scope.launch {
            feed.deliveries.collect { (_, outcome) ->
                if (outcome is Delivery.Rejected) notice("消息未送达，" + outcome.reason.explanation())
            }
        }
        scope.launch {
            callMedia.observe(getApplication(), feed.calls) { call, message ->
                notice(message)
                end(call)
            }
        }
        scope.launch {
            feed.calls.state.collectLatest { call ->
                val startedNew = state.value.call == null && call != null
                state.update {
                    it.copy(
                        call = call,
                        notice = if (startedNew) null else it.notice,
                    )
                }
                if (call != null && call.phase != CallPhase.CONNECTED) {
                    delay((call.deadline - System.currentTimeMillis()).coerceAtLeast(1))
                    guarded { feed.calls.timeout(call.id) }
                }
            }
        }
        scope.launch {
            feed.calls.ended.collect { event ->
                notice(formatCallEndedNotice(event))
            }
        }
        scope.launch {
            feed.calls.ticket.collectLatest { ticket ->
                state.update { it.copy(ticket = ticket) }
                if (ticket != null) {
                    delay((ticket.expires - System.currentTimeMillis() - 30_000).coerceAtLeast(5_000))
                    guarded { feed.calls.renew(ticket.call) }
                }
            }
        }
        scope.launch(Dispatchers.IO) { guarded { feed.run() } }
    }

    private fun MutableStateFlow<ClientState>.updateProfile(profile: Profile) {
        update { old ->
            if (old.id?.user == profile.user && (old.profile?.revision ?: 0L) <= profile.revision)
                old.copy(profile = profile)
            else old
        }
    }

    suspend fun ownPresentation(id: Identity): ProfileResult.Visible? {
        val client = account ?: return null
        val visible = client.profiles(id).contacts(listOf(id.user))[id.user] as? ProfileResult.Visible ?: return null
        val profile = visible.profile ?: return null
        if (state.value.id != id) return null
        state.updateProfile(profile)
        return visible.takeIf { state.value.profile == profile }
    }

    fun notice(message: String?) { state.update { it.copy(notice = message) } }
    private fun report(e: Exception) {
        if (e is CancellationException) throw e
        // A rejected renewal already transitions to the sign-in screen. Only a
        // failed sign-in should show a password error there.
        if (e is AccountFailure && e.status in setOf(401, 403) &&
            account?.sessionRejected == true && state.value.id != null) return
        notice(when (e) {
            is AccountFailure -> when (e.status) {
                401 -> "账号或密码不正确"
                403 -> "当前账号没有操作权限"
                404 -> "未找到对应内容"
                409 -> "内容已发生变化，请刷新后重试"
                429 -> "操作过于频繁，请稍后重试"
                else -> "服务暂时不可用，请重试"
            }
            is DownloadRestricted -> "当前网络不允许下载，请检查下载与网络设置"
            is VideoTooLarge -> if (e.raw) "请选择不超过 500 MB 的视频" else "视频超过 50 MB，请缩短视频或降低分辨率"
            is OverlappingCopy -> "此附件正在复制到该会话，请先查看原操作"
            is OverlappingForward -> "有重叠的转发尚未确认，请先查看原操作"
            is IllegalArgumentException -> "请检查输入格式"
            is com.composeim.network.ServerFailure -> when (e.code) {
                "CALL_BUSY" -> "对方正在通话中"
                "CALL_UNAVAILABLE" -> "服务端尚未启用音视频通话"
                "CALL_PERMISSION_DENIED" -> "仅互为好友且未拉黑的联系人可发起通话"
                else -> "请求未完成，请稍后重试"
            }
            is ContactRejected -> "联系人状态已变化，请刷新"
            is PreferenceRejected -> "设置未保存，请刷新后重试"
            else -> "请求未完成，请检查网络后重试"
        })
    }

    private suspend fun guarded(task: suspend () -> Unit) {
        try { task() } catch (e: Exception) { report(e) }
    }

    fun security(action: SecurityAction?) {
        if (!state.value.busy) state.update { it.copy(security = action, securityFeedback = null, uncertain = false) }
    }

    fun updatePassword(handle: String, current: String, next: String, code: String) {
        val client = account ?: return
        val action = state.value.security ?: return
        val id = state.value.id
        if (state.value.busy || state.value.uncertain) return
        state.update { it.copy(busy = true, securityFeedback = null) }
        viewModelScope.launch {
            try {
                when (action) {
                    SecurityAction.CHANGE -> client.changePassword(checkNotNull(id), handle.trim(), current, next)
                    SecurityAction.SETUP -> client.enableRecoveryCode(checkNotNull(id), handle.trim(), current, code)
                    SecurityAction.RECOVER -> client.recoverPassword(handle.trim(), code.trim(), next)
                }
                if (action == SecurityAction.CHANGE) state.first { it.id == null }
                state.update { it.copy(security = null, notice = if (action == SecurityAction.SETUP)
                    "新恢复码已启用，旧码已失效" else "密码已更新，请使用新密码登录并重新设置恢复码") }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                val failure = e as? AccountFailure
                val definite = e is IllegalArgumentException || failure?.status in setOf(400, 401, 429)
                val message = when {
                    failure?.status == 401 -> "账号、当前密码或恢复码不正确"
                    failure?.status == 429 -> "操作过于频繁，请稍后重试"
                    definite -> "请检查账号、密码和恢复码格式"
                    action == SecurityAction.SETUP -> "恢复码可能已启用。请保留已保存的副本，稍后用同一码核对。"
                    else -> "密码可能已经更新。请先用新密码登录核对，再决定是否重试。"
                }
                state.update { it.copy(securityFeedback = message, uncertain = !definite) }
            } finally { state.update { it.copy(busy = false) } }
        }
    }

    fun signIn(handle: String, password: String, registration: Registration?) {
        if (state.value.busy || account == null) return
        state.update { it.copy(busy = true, notice = null) }
        viewModelScope.launch {
            try { guarded { account.signIn(handle.trim(), password, registration) } }
            finally { state.update { it.copy(busy = false) } }
        }
    }

    fun foreground(value: Boolean) {
        callMedia.foreground.value = value
        alerts?.foreground = value
        if (value) state.update { it.copy(alertsEnabled = alerts?.enabled == true,
            remoteEnabled = remotePush != null && alerts?.remoteEnabled == true) }
        runtime?.activity?.foreground(value)
    }
    fun input(room: UUID, value: Boolean) { runtime?.activity?.input(room, value) }

    fun dial(room: UUID, video: Boolean) { action { _, _, feed -> feed.calls.dial(room, video) } }
    fun answer(call: DirectCall) { action { _, _, feed -> feed.calls.answer(call.id) } }
    fun end(call: DirectCall) { action { _, _, feed -> feed.calls.end(call.id) } }
    fun video(call: DirectCall, enabled: Boolean) { action { _, _, feed -> feed.calls.setVideo(call.id, enabled) } }

    @Volatile
    private var imagePipelineInstance: ImImagePipeline? = null

    internal fun imagePipeline(context: Context): ImImagePipeline =
        imagePipelineInstance ?: synchronized(this) {
            imagePipelineInstance ?: ImImagePipeline(context, this).also { imagePipelineInstance = it }
        }

    override fun onCleared() {
        imagePipelineInstance?.shutdown()
        imagePipelineInstance = null
        super.onCleared()
    }

    fun signOut() {
        viewModelScope.launch { guarded { account?.signOut() } }
    }

    private fun action(task: suspend (AccountClient, Identity, MessagingClient) -> Unit): Job? {
        val id = state.value.id ?: return null
        val feed = runtime ?: return null
        val client = account ?: return null
        val scope = CoroutineScope(viewModelScope.coroutineContext + (owner ?: return null))
        return scope.launch { guarded { task(client, id, feed) } }
    }

    private suspend fun RoomHistory.pages(room: UUID, count: Int, through: Long?): ImmutableList<RoomMessage> {
        val rows = persistentListOf<RoomMessage>().builder()
        while (rows.size < count || (through != null && rows.last().sequence > through)) {
            val size = if (rows.size < count) minOf(count - rows.size, 500) else 50
            val batch = messages(room, rows.lastOrNull()?.sequence, size)
            rows.addAll(batch)
            if (batch.size < size) break
        }
        return rows.build()
    }

    fun locate(room: UUID, message: UUID) = locate(room, message, null)
    fun locateFile(entry: ChatFile) = locate(entry.room, entry.message, entry)

    private fun locate(room: UUID, message: UUID, entry: ChatFile?) {
        if (state.value.rooms.none { it.entry.room == room && it.status is ConversationStatus.Ready }) {
            notice("原会话暂不可用")
            return
        }
        val initial = state.value.selected
        action { _, _, feed ->
            if (entry != null && !feed.resolveFile(entry)) {
                notice("原消息已不可用")
                return@action
            }
            if (feed.history.messages(room, limit = 1).isEmpty()) {
                notice("原消息已不可用")
                return@action
            }
            val current = state.value
            if (current.selected != initial || current.rooms.none { it.entry.room == room && it.status is ConversationStatus.Ready })
                return@action
            if (initial != room) open(room, resumeReading = false)
            if (initial == room && entry != null && current.messages.none { it.id == message }) {
                val rows = feed.history.messages(room).toPersistentList()
                if (state.value.selected != room) return@action
                limit = 50
                state.update { it.copy(messages = rows, canLoad = rows.size == limit, anchor = message, readingOffset = null) }
            } else state.update { it.copy(anchor = message, readingOffset = null) }
        }
    }

    fun located() { state.update { it.copy(anchor = null, readingOffset = null) } }

    fun open(room: UUID?, resumeReading: Boolean = true) {
        pendingRoom = null
        state.value.selected?.let(::flushMessageEdit)
        task?.saveChat(state.value.id, room)
        val position = if (room != null && resumeReading) memory?.position(room) else null
        loading?.cancel()
        readerJob?.cancel()
        memberJob?.cancel()
        limit = 50
        oldestVisible = null
        state.update { it.copy(
            notice = null, messageEdit = null, withdrawals = persistentListOf(), savedEdits = persistentListOf(), readers = null, memberPanel = null, roster = null, policy = null, nickname = null,
            board = GroupBoard(), groupConfirmation = null, pendingGroup = null, attachment = null, anchor = position?.message, readingOffset = position?.offset, canLoad = false, historyIncomplete = false, starting = false, selected = room, notices = persistentListOf(), messages = persistentListOf(), queued = persistentListOf(), failed = persistentListOf()) }
        runtime?.open(room)
        if (room != null) action { _, _, feed ->
            editWrites.withLock { refreshEdits(room, feed) }
        }
        if (room != null) action { _, id, _ ->
            val pending = AttachmentDraft(getApplication(), id, room).pending()
            if (state.value.selected == room) state.update { it.copy(attachment = pending?.name) }
        }
        if (room != null) action { _, id, feed ->
            val inbox = feed.state.value
            if (inbox.rooms.none { it.entry.room == room && it.status is ConversationStatus.Ready }) return@action
            if (inbox.online && inbox.activeRoom != room && state.value.anchor != null) return@action
            val rows = feed.history.messages(room).toPersistentList()
            val notices = if (inbox.rooms.any { it.entry.room == room && it.entry.kind == ConversationKind.DIRECT })
                PersonalSync(getApplication(), id).timelineNotices(room).toPersistentList() else persistentListOf()
            val incomplete = feed.history.coverage(room).historyIncomplete
            if (feed.state.value === inbox && state.value.selected == room && state.value.messages.isEmpty()) {
                state.update { it.copy(messages = rows, notices = notices, historyIncomplete = incomplete, canLoad = rows.size == limit,
                    failed = inbox.failed.filter { item -> item.message.room == room }.toPersistentList(),
                    queued = inbox.pending.filter { item -> item.room == room }.toPersistentList()) }
            }
        }
    }

    fun visible(room: UUID, sequence: Long) { runtime?.markVisible(room, sequence) }

    fun more(room: UUID) {
        if (loading?.isActive == true || state.value.selected != room) return
        loading = action { _, _, feed ->
            val prior = state.value.messages
            val batch = feed.history.messages(room, prior.lastOrNull()?.sequence, 50)
            if (state.value.messages == prior && state.value.selected == room) {
                limit = prior.size + 50
                state.update { it.copy(messages = prior.toPersistentList().addAll(batch), canLoad = batch.size == 50) }
            }
        }
    }

    fun resolveFailed(id: UUID, retry: Boolean) {
        action { _, identity, feed ->
            if (retry) schedule(identity)
            feed.resolveFailed(id, retry)
        }
    }

    private suspend fun mentions(client: AccountClient, id: Identity, room: UUID, handles: String): List<MentionTarget>? {
        if (handles.isBlank()) return emptyList()
        if (state.value.rooms.none { it.entry.room == room && it.entry.kind == ConversationKind.GROUP }) {
            notice("仅群聊支持提及成员")
            return null
        }
        return try {
            val directory = client.profiles(id)
            resolveMentions(handles) { directory.resolve(it).current?.id }
        } catch (failure: InvalidMention) {
            notice(failure.feedback)
            null
        }
    }

    fun send(room: UUID, draft: MessageDraft, reply: UUID?, onQueued: () -> Unit) {
        val book = memory ?: return
        val version = book.version(room, draft)
        action { client, id, feed ->
            if (!sending.add(room)) return@action
            try {
                if (state.value.sendingRestrictedInGroup == room) return@action
                val targets = mentions(client, id, room, draft.handles) ?: return@action
                if (state.value.sendingRestrictedInGroup == room) return@action
                schedule(id)
                book.enqueue(room, version) {
                    feed.send(room, draft.text, reply = reply, spans = draft.outgoing(), mentions = targets, draftVersion = version)
                }
                onQueued()
                if (!state.value.online) notice("消息已保存，连接后发送")
            } finally { sending.remove(room) }
        }
    }

    val profileHints: ProfileHints? get() = runtime?.profileHints

    suspend fun refreshContacts(viewer: Identity, users: Set<UUID>) {
        val client = account ?: return
        val before = state.value
        if (before.id != viewer || !before.online || before.loadingContacts) return
        val original = before.people.filter { it.id in users }.associateBy { it.id }
        if (original.isEmpty()) return
        val generation = peopleJob
        // One hints frame contains at most 16 keys. Merge the bounded retry before re-sorting.
        val results = mutableMapOf<UUID, ProfileResult>()
        try {
            contactBatches(original.keys, client.profiles(viewer)::contacts).collect { results.putAll(it) }
        } catch (error: Exception) {
            currentCoroutineContext().ensureActive()
        }
        val current = state.value
        if (generation !== peopleJob || current.id != viewer || !current.online || current.loadingContacts) return
        val incomplete = original.keys.any { results[it] == null || results[it] == ProfileResult.Retry }
        val sorted = withContext(Dispatchers.Default) {
            current.people.map { row ->
                if (original[row.id] !== row) row
                else row.copy(display = results[row.id] as? ProfileResult.Visible)
            }.byContactName()
        }
        state.update {
            if (generation === peopleJob && it.people === current.people && it.id == viewer && it.online)
                it.copy(people = sorted, incompleteContacts = it.incompleteContacts || incomplete)
            else it
        }
    }

    fun refreshDirectory() { runtime?.refresh() }

    fun people() {
        peopleJob?.cancel()
        peopleJob = action { client, id, _ ->
            val directory = PersonalSync(getApplication(), id).contacts()
            val list = directory.relationships.filterNot { it.target in directory.blocked }
            val blocked = directory.blocked.toPersistentMap()
            val pending = client.contacts(id).pending().toPersistentList()
            // Keep ordering stable during hydration. Freeze names before sorting as leases can expire.
            val old = state.value
            var rows = withContext(Dispatchers.Default) {
                val previous = old.people.associateBy { it.id }
                list.map { item ->
                    val display = previous[item.target]?.takeIf { old.online && it.status == item.status }?.display
                        ?.takeIf { it.profile != null }
                    ContactRow(item.target, item.status, display)
                }.byContactName()
            }
            val load = state.value.online && rows.isNotEmpty()
            state.update { it.copy(blocked = blocked, unresolved = pending, people = rows,
                loadingContacts = load, incompleteContacts = false) }
            if (!load) return@action
            val missing = mutableSetOf<UUID>()
            try {
                val positions = rows.withIndex().associate { it.value.id to it.index }
                contactBatches(positions.keys, client.profiles(id)::contacts).collect { batch ->
                    currentCoroutineContext().ensureActive()
                    rows = rows.mutate { builder ->
                        for ((key, result) in batch) {
                            val index = positions.getValue(key)
                            if (result == ProfileResult.Retry) missing.add(key) else missing.remove(key)
                            builder[index] = builder[index].copy(display = result as? ProfileResult.Visible)
                        }
                    }
                    state.update { it.copy(people = rows) }
                }
                val sorted = withContext(Dispatchers.Default) { rows.byContactName() }
                state.update { it.copy(people = sorted, loadingContacts = false, incompleteContacts = missing.isNotEmpty()) }
            } catch (error: Exception) {
                currentCoroutineContext().ensureActive()
                state.update { it.copy(loadingContacts = false, incompleteContacts = true) }
                throw error
            }
        }
    }

    fun manage(target: UUID, change: ContactAction, withdraw: Boolean = false) {
        action { client, id, feed ->
            val contacts = client.contacts(id)
            val current = contacts.state(target)
            // REMOVE is shared by request withdrawal and friendship deletion.
            val matches = when (change) {
                ContactAction.REMOVE -> if (withdraw) current.relationship == "pending" && current.requestedBy == id.user
                    else current.relationship == "accepted"
                ContactAction.ACCEPT, ContactAction.REJECT -> current.relationship == "pending" && current.requestedBy == target
                ContactAction.BLOCK -> !current.blocked && current.relationship == "accepted"
                ContactAction.UNBLOCK -> current.blocked
                ContactAction.REQUEST -> current.relationship == "none" && !current.blocked
            }
            try {
                if (!matches) return@action notice("联系人状态已变化，请重新确认")
                contacts.change(contacts.prepare(current, change))
            } finally {
                feed.refresh()
                people()
            }
        }
    }

    fun resume(command: ContactCommand) {
        action { client, id, feed ->
            val contacts = client.contacts(id)
            try {
                if (command.action == null) open(contacts.openDirectRoom(command)) else contacts.change(command)
            } finally {
                feed.refresh()
                people()
            }
        }
    }

    private var readerJob: Job? = null

    fun readers(room: UUID, message: UUID?, more: Boolean = false) {
        readerJob?.cancel()
        if (!more) state.update { it.copy(readers = null) }
        if (message == null) return
        val previous = state.value.readers?.takeIf { it.message == message }
        readerJob = action { _, _, feed ->
            val page = feed.readers(room, message, previous?.next)
            currentCoroutineContext().ensureActive()
            val users = (previous?.users.orEmpty() + page.users).distinct().toPersistentList()
            if (state.value.selected == room) state.update { it.copy(readers = SeenBy(message, users, page.next)) }
        }
    }

    private val avatarReads = Semaphore(3)

    suspend fun memberNames(room: UUID, users: List<UUID>): Map<UUID, ProfileResult> {
        val id = state.value.id ?: return emptyMap()
        if (state.value.selected != room) return emptyMap()
        val results = account?.profiles(id)?.members(room, users) ?: return emptyMap()
        return if (state.value.id == id && state.value.selected == room) results else emptyMap()
    }

    suspend fun groupPhoto(room: UUID, manage: Boolean): GroupPhoto? = avatarReads.withPermit {
        val id = state.value.id ?: return@withPermit null
        val client = account ?: return@withPermit null
        val api = client.groupAvatars(id)
        val pending = if (manage) api.pending(room) else null
        val view = api.view(room)
        if (manage && state.value.roster?.takeIf { it.room == room }?.revision != view.membership)
            return@withPermit null
        GroupPhoto(view, pending).takeIf { state.value.id == id && view.valid() }
    }

    suspend fun groupPreview(view: GroupAvatarView): android.graphics.Bitmap? = avatarReads.withPermit {
        val id = state.value.id ?: return@withPermit null
        val bytes = account?.resources(id)?.groupAvatar(view) ?: return@withPermit null
        avatarBitmap(128) { bytes.inputStream() }.takeIf { state.value.id == id && view.valid() }
    }

    fun changeGroupPhoto(view: GroupAvatarView, image: ByteArray?, resolve: AvatarCommand? = null, close: Boolean = false) {
        val room = view.room
        if (state.value.savingAvatar != null || state.value.selected != room) return
        action { client, id, feed ->
            state.update { it.copy(savingAvatar = room) }
            try {
                val api = client.groupAvatars(id)
                val outcome = if (resolve != null) {
                    api.recover(resolve, closeIfAbsent = close)
                } else {
                    val roster = state.value.roster
                    if (!state.value.online || roster?.room != room || roster.revision != view.membership ||
                        !view.canManage || !view.valid()) return@action notice("请刷新群成员后重试")
                    val media = image?.let { client.resources(id).uploadAvatar(it, room = room) }
                    api.apply(AvatarCommand(room, view.revision, media))
                }
                notice(when (outcome) {
                    is AvatarResult.Saved -> "群头像已更新"
                    is AvatarResult.Rejected -> "群头像未更改，请检查权限和最新版本"
                    AvatarResult.Pending -> "尚未确认群头像操作"
                })
                feed.refresh()
            } finally {
                state.update { it.copy(savingAvatar = null, avatarVersion = it.avatarVersion + 1) }
            }
        }
    }

    private var memberJob: Job? = null
    private var editingGroup: Job? = null

    fun members(room: UUID?) {
        if (room != null && state.value.selected != room) return
        memberJob?.cancel()
        fun reset(panel: MemberPanel?) {
            state.update { it.copy(memberPanel = panel, roster = null, policy = null, nickname = null) }
        }
        reset(if (room == null) null else MemberPanel.LOADING)
        if (room == null) return
        memberJob = action { client, id, feed ->
            val accessChanges = state.map { it.online to it.groupAccess(room) }.distinctUntilChanged()
            accessChanges.collectLatest { (online, access) ->
                if (!online) return@collectLatest reset(MemberPanel.WAITING)
                if (access == null) return@collectLatest reset(MemberPanel.FAILED)
                reset(MemberPanel.LOADING)
                try {
                    val pending = client.groupAdmin(id).pending().find { it.room == room }
                    val (roster, policy) = feed.groupManagement(room)
                    currentCoroutineContext().ensureActive()
                    if (roster.revision < access.membership || policy.revision < access.policyRevision)
                        return@collectLatest reset(MemberPanel.FAILED)
                    if (state.value.groupAccess(room) != access) return@collectLatest
                    state.update { it.copy(memberPanel = MemberPanel.READY, roster = roster, policy = policy, pendingGroup = pending) }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    currentCoroutineContext().ensureActive()
                    return@collectLatest reset(MemberPanel.FAILED)
                }
                guarded {
                    val nickname = client.nicknames(id).read(room)
                    currentCoroutineContext().ensureActive()
                    state.update { if (it.roster?.room == room) it.copy(nickname = nickname) else it }
                }
            }
        }
    }

    fun retryMembers(room: UUID) {
        if (state.value.selected != room) return
        runtime?.refresh()
        members(room)
    }

    suspend fun permissions(room: UUID): Set<GroupPermission> {
        val access = state.value.groupAccess(room) ?: return emptySet()
        return readPermissions(runtime ?: return emptySet(), access)
    }

    private suspend fun readPermissions(feed: MessagingClient, access: GroupAccess): Set<GroupPermission> {
        val room = access.entry.room
        return resolveGroupPermissions({ runtime === feed && state.value.groupAccess(room) == access }) {
            feed.currentPermissions(room, access.membership, access.policyRevision)
        }
    }

    fun messageAdministration(room: UUID, message: UUID, redactRevision: Long? = null) {
        val access = state.value.groupAccess(room) ?: return
        action { client, id, _ ->
            val api = client.groupAdmin(id)
            val pending = api.pending().find { it.room == room }
            val command = pending ?: if (redactRevision != null) api.redaction(room, message, redactRevision)
                else api.pinChange(room, message)
            state.update {
                if (it.groupAccess(room) == access) it.copy(groupConfirmation = command, pendingGroup = pending) else it
            }
        }
    }

    fun dismissGroup() { state.update { it.copy(groupConfirmation = null) } }

    fun saveGroup(command: GroupCommand, expected: GroupAccess?) {
        if (expected == null || state.value.groupAccess(command.room) != expected || editingGroup?.isActive == true) return
        editingGroup = action { client, id, feed ->
            val api = client.groupAdmin(id)
            state.update { it.copy(pendingGroup = command) }
            val result = try { api.apply(command) } finally {
                feed.refresh()
                val pending = api.pending().find { it.room == command.room }
                if (state.value.selected == command.room) state.update { it.copy(pendingGroup = pending) }
            }
            if (state.value.selected != command.room) return@action
            val leaving = (command.edit as? GroupEdit.Membership)?.add == false
            if ((leaving || command.edit is GroupEdit.Dissolve) && result is GroupResult.Saved) {
                open(null)
                return@action notice(if (leaving) "已退出群聊" else "群聊已解散")
            }
            if (state.value.roster != null) members(command.room)
            notice(when (result) {
                is GroupResult.Rejected -> "操作未生效，请检查权限和最新群信息"
                is GroupResult.Saved -> "群信息已更新"
                GroupResult.Pending -> "结果待确认，请在群成员中查看"
            })
        }
    }

    fun directByHandle(handle: String) {
        action { client, id, _ ->
            val target = client.profiles(id).resolve(handle.trim()).current?.id ?: return@action notice("未找到此用户")
            require(target != id.user)
            direct(target)
        }
    }

    suspend fun resolveFriend(handle: String): FriendCandidate? {
        val id = state.value.id ?: return null
        val client = account ?: return null
        val lookup = client.profiles(id).resolve(handle.trim())
        val target = lookup.current?.id ?: return null
        if (target == id.user) throw SelfLookup()
        val baseline = client.contacts(id).state(target)
        if (baseline.blocked || lookup.current == null || state.value.id != id) return null
        return FriendCandidate(id, lookup, baseline)
    }

    class SelfLookup : Exception()

    fun requestFriend(candidate: FriendCandidate) {
        action { client, id, feed ->
            val baseline = candidate.baseline
            if (candidate.viewer != id || candidate.lookup.current?.id != baseline.target ||
                baseline.relationship != "none" || baseline.blocked) return@action notice("请重新查找要添加的用户")
            val contacts = client.contacts(id)
            try {
                contacts.change(contacts.prepare(baseline, ContactAction.REQUEST))
                notice("好友申请已发送")
            } finally { feed.refresh(); people() }
        }
    }

    fun respond(target: UUID, accept: Boolean) {
        manage(target, if (accept) ContactAction.ACCEPT else ContactAction.REJECT)
    }

    fun direct(target: UUID) {
        val id = state.value.id ?: return
        val pending = state.value.unresolved.find { it.action == null && it.target == target }
        resume(pending ?: ContactCommand(id.user, target, null, 0))
    }

    internal suspend fun roomFiles(query: RoomFileQuery, fetch: Boolean): RoomFileProgress {
        val id = checkNotNull(state.value.id)
        val feed = checkNotNull(runtime)
        check(state.value.selected == query.room)
        val result = if (fetch) feed.history.syncFiles(checkNotNull(account).resources(id), query)
            else feed.history.fileProgress(query)
        if (runtime !== feed || state.value.selected != query.room) throw CancellationException("Room changed")
        return result
    }

    internal fun filePages(query: FileQuery, after: FileCursor?): Flow<ChatFilePage> {
        val feed = runtime ?: return emptyFlow()
        return feed.history.fileChanges.map {
            val page = feed.history.files(query, after)
            if (runtime !== feed) throw CancellationException("Account changed")
            page
        }
    }

    internal fun changeOriginal(file: ChatFile, operation: OriginalAction) = action { client, id, feed ->
        val room = file.room
        if (room in downloading) return@action
        downloading[room] = currentCoroutineContext().job
        state.update { it.copy(activeDownloads = it.activeDownloads.add(room)) }
        try {
            val history = feed.history
            val result = when (operation) {
                OriginalAction.REMOVE -> if (history.removeCachedOriginal(file)) "已清理本机副本"
                    else "文件已保留、正在使用或已清理"
                OriginalAction.UNPIN -> {
                    history.setOriginalRetained(file, false)
                    storage()
                    "已取消保留"
                }
                OriginalAction.PIN -> {
                    if (file.cached) history.setOriginalRetained(file, true)
                    else {
                        DownloadNetwork(getApplication(), id).checkRequest()
                        history.retain(file, client.resources(id))
                    }
                    "已保留在本机"
                }
                OriginalAction.DOWNLOAD -> {
                    DownloadNetwork(getApplication(), id).checkRequest()
                    if (file.info.size > storage().cache.quota.bytes) return@action notice("文件超过缓存上限，可选择保留在本机")
                    history.downloadOriginal(file, client.resources(id))
                    storage()
                    "已下载到本机"
                }
            }
            if (runtime === feed) notice(result)
        } finally {
            downloading.remove(room)
            state.update { it.copy(activeDownloads = it.activeDownloads.remove(room)) }
        }
    }

    private suspend fun libraryResources(viewer: Identity, entry: ChatFile): Resources {
        val feed = checkNotNull(runtime)
        feed.history.checkFileAccess(entry)
        DownloadNetwork(getApplication(), viewer).checkRequest()
        check(runtime === feed && state.value.id == viewer && state.value.call == null)
        return checkNotNull(account).resources(viewer)
    }

    suspend fun libraryPlayback(viewer: Identity, entry: ChatFile) =
        libraryResources(viewer, entry).playback(entry.room, entry.message, entry.media)

    suspend fun libraryDownload(viewer: Identity, entry: ChatFile, output: java.io.OutputStream) {
        libraryResources(viewer, entry).downloadTo(entry.room, entry.message, entry.media) { output }
        libraryResources(viewer, entry)
    }

    suspend fun libraryImage(viewer: Identity, entry: ChatFile, progress: (Long, Long) -> Unit) =
        withContext(Dispatchers.IO) {
            val resources = libraryResources(viewer, entry)
            val temp = java.io.File.createTempFile("preview-", ".tmp", getApplication<Application>().cacheDir)
            try {
                resources.downloadTo(entry.room, entry.message, entry.media, progress) { temp.outputStream() }
                ensureActive()
                val gif = entry.info.type == "image/gif"
                val image = temp.displayImage(if (gif) 1280 else 2048, gif)
                libraryResources(viewer, entry)
                image
            } finally { temp.delete() }
        }

    internal suspend fun transferSnapshot(): TransferSnapshot {
        val id = checkNotNull(state.value.id)
        val context = getApplication<Application>()
        val uploads = AttachmentDraft.transfers(context, id)
        val downloads = DownloadQueue(context, id).pending()
        val copies = checkNotNull(runtime).attachmentCopies.pending()
        if (state.value.id != id) throw CancellationException("Account changed")
        return TransferSnapshot(uploads.toPersistentList(), downloads.toPersistentList(), copies.toPersistentList())
    }

    internal suspend fun storage(clearBefore: Long? = null, update: CacheQuota? = null): LibraryStorage {
        val id = checkNotNull(state.value.id)
        val library = checkNotNull(shelf)
        val usage = library.storage(checkNotNull(runtime).history, clearBefore, update)
        val result = withContext(Dispatchers.IO) {
            val root = getApplication<Application>().noBackupFilesDir
            fun size(folder: String, extension: String) = java.io.File(root, "$folder-${id.user}-${id.device}")
                .listFiles().orEmpty().filter { it.isFile && it.extension == extension }.sumOf { it.length() }
            LibraryStorage(usage, size("uploads", "data"), size("transfers", "part") + size("uploads", "tmp"))
        }
        if (shelf !== library) throw CancellationException("Account changed")
        return result
    }

    internal fun retryDocument(save: DocumentSave) = saveDocument(save, true) { _, _ -> }

    internal fun removeDocument(save: DocumentSave) = action { _, id, _ ->
        if (save.room !in downloading) DownloadQueue(getApplication(), id).remove(save)
    }

    fun search(query: String, room: UUID?, filter: HistoryFilter, from: Long, through: Long, sender: UUID?): Flow<HistoryPage> =
        runtime?.history?.searchPages(query, room, filter, from, through, sender = sender) ?: emptyFlow()

    private var favoriteJob: Job? = null

    fun favorites(more: Boolean = false, focus: UUID? = null) {
        val before = if (more) state.value.savedNext ?: return else null
        val previous = state.value.saved
        favoriteJob?.cancel()
        favoriteJob = action { client, id, _ ->
            state.update { it.copy(savedLoading = true, savedError = false) }
            try {
                val api = client.favorites(id)
                val items = if (more) previous.toMutableList() else mutableListOf()
                var cursor = before
                // Keep the loaded window when a personal sync event refreshes the list.
                do {
                    val page = api.list(cursor)
                    items.addAll(page.items)
                    cursor = page.next
                } while (cursor != null && items.size < previous.size && page.items.isNotEmpty())
                // A restored task can point beyond the refreshed window. Fetch just that
                // snapshot without inserting out-of-order rows into the paged list.
                val detail = if (focus != null && cursor != null && items.none { it.id == focus } &&
                    focus !in state.value.removingFavorites) {
                    try { api.detail(focus) }
                    catch (error: AccountFailure) {
                        if (error.status != 404 && error.status != 410) throw error
                        null
                    }
                } else null
                ensureActiveAccount(id)
                state.update { it.copy(savedDetail = detail, savedLoaded = true, saved = items.distinctBy { item -> item.id }.toPersistentList(),
                    savedNext = cursor, savedLoading = false) }
            } catch (failure: Exception) {
                if (failure is CancellationException) throw failure
                state.update { it.copy(savedLoading = false, savedError = true) }
                if (!more && previous.isEmpty() && (failure !is AccountFailure || failure.status >= 500)) {
                    val local = PersonalSync(getApplication(), id).savedMessages()
                    ensureActiveAccount(id)
                    state.update { it.copy(saved = local.toPersistentList(), savedNext = null, savedDetail = null) }
                }
            }
        }
    }

    private suspend fun ensureActiveAccount(id: Identity) {
        currentCoroutineContext().ensureActive()
        if (state.value.id != id) throw CancellationException("Account changed")
    }

    private fun resourcesFor(item: Favorite, file: SavedAttachment): Resources {
        val current = state.value
        check(current.favorite(item.id) == item && file in item.attachments)
        return checkNotNull(account).resources(checkNotNull(current.id))
    }

    suspend fun savedPlayback(item: Favorite, file: SavedAttachment) =
        resourcesFor(item, file).playbackFavorite(item.id, file.media)

    suspend fun savedImage(item: Favorite, file: SavedAttachment, progress: (Long, Long) -> Unit) =
        withContext(Dispatchers.IO) {
            val temp = java.io.File.createTempFile("preview-", ".tmp", getApplication<Application>().cacheDir)
            try {
                DownloadNetwork(getApplication(), checkNotNull(state.value.id)).checkRequest()
                resourcesFor(item, file).downloadFavoriteTo(item.id, file.media, progress) { temp.outputStream() }
                ensureActive()
                val gif = file.contentType.startsWith("image/gif")
                temp.displayImage(if (gif) 1280 else 2048, gif)?.takeIf { state.value.favorite(item.id) == item }
            } finally { temp.delete() }
        }

    suspend fun exportFavorite(item: Favorite, file: SavedAttachment, uri: android.net.Uri, progress: (Long, Long) -> Unit) {
        require(uri.scheme == "content")
        DownloadNetwork(getApplication(), checkNotNull(state.value.id)).checkRequest()
        resourcesFor(item, file).downloadFavoriteTo(item.id, file.media, progress) {
            check(state.value.favorite(item.id) == item)
            getApplication<Application>().contentResolver.openOutputStream(uri, "wt") ?: throw java.io.FileNotFoundException()
        }
    }

    private val copying = mutableSetOf<UUID>()

    fun copyAttachments(room: UUID, message: RoomMessage, target: UUID) {
        action { _, id, feed ->
            val snapshot = state.value
            check(snapshot.selected == room && snapshot.messages.any {
                it.id == message.id && !it.withdrawn && it.media == message.media
            })
            check(target != room && snapshot.rooms.any { it.entry.room == target && it.details.allowsSending })
            val job = feed.attachmentCopies.enqueue(room, message, target)
            state.update { it.copy(copies = (it.copies + job).toPersistentList()) }
            schedule(id)
            resumeCopy(job)
        }
    }

    fun setCopyPaused(job: AttachmentCopy, paused: Boolean) {
        action { _, id, feed ->
            val api = feed.attachmentCopies
            val changed = (if (paused) api.pause(job.id) else api.resume(job.id)) ?: return@action
            state.update { prior ->
                prior.copy(copies = prior.copies.map { if (it.id == job.id) changed else it }.toPersistentList())
            }
            if (!paused) {
                schedule(id)
                resumeCopy(changed)
            }
        }
    }

    fun resumeCopy(job: AttachmentCopy, cancel: Boolean = false, queued: (() -> Unit)? = null) {
        if (!cancel && job.paused) return
        action { _, id, feed ->
            val api = feed.attachmentCopies
            if (!cancel && !copying.add(job.id)) return@action
            try {
                var unavailable = false
                var delayMillis = 500L
                while (true) {
                    val result = try {
                        if (cancel) api.cancel(job.id) else api.advance(job.id)
                    } catch (e: AccountFailure) {
                        if (!cancel && job.sticker != null && e.status == 404) {
                            // An account sticker can disappear on another device. Never re-upload its cached pixels.
                            unavailable = true
                            api.cancel(job.id)
                        } else {
                            if (e.status !in listOf(429, 503)) throw e
                            delayMillis = maxOf(delayMillis, (e.retryAfterSeconds ?: 1L).coerceIn(1L, 86400L) * 1000)
                            CopyResult.WAITING
                        }
                    } catch (e: com.composeim.protocol.InvalidFrame) { throw e }
                    catch (_: java.io.IOException) { CopyResult.WAITING }
                    if (result == CopyResult.PAUSED) break
                    if (result == CopyResult.FAILED) {
                        notice("附件无法复制，请取消任务后重新选择")
                        break
                    }
                    if (result != CopyResult.WAITING) {
                        if (result == CopyResult.QUEUED) {
                            schedule(id)
                            queued?.invoke()
                        }
                        if (state.value.copies.any { it.id == job.id }) {
                            state.update { it.copy(copies = it.copies.filterNot { task -> task.id == job.id }.toPersistentList()) }
                            when {
                                unavailable && result == CopyResult.CANCELLED -> {
                                    notice("表情已不可用，请重新选择")
                                    refreshStickers()
                                }
                                result == CopyResult.CANCELLED -> notice("已取消复制")
                                job.sticker == null -> notice("附件已加入发送队列")
                            }
                        }
                        break
                    }
                    delay(delayMillis)
                    delayMillis = (delayMillis * 2).coerceIn(1000L, 15000L)
                }
            } finally {
                if (!cancel) copying.remove(job.id)
            }
        }
    }

    private val forwarding = mutableSetOf<UUID>()

    fun forward(item: ForwardPlan) {
        action { client, id, _ ->
            schedule(id)
            check(state.value.rooms.none { it.entry.room in item.targets && !it.details.allowsSending })
            val plan = client.forwarding(id).enqueue(item)
            state.update { prior ->
                if (prior.forwards.any { it.operation == plan.operation }) prior
                else prior.copy(forwards = (prior.forwards + plan).toPersistentList())
            }
            resumeForward(plan, submit = plan.operation == item.operation)
        }
    }

    fun resumeForward(plan: ForwardPlan, cancel: Boolean = false, submit: Boolean = false) {
        action { client, id, feed ->
            val api = client.forwarding(id)
            if (cancel) {
                if (!api.requestCancellation(plan)) return@action
                notice("已请求取消尚未开始的转发")
            }
            val key = plan.operation
            if (!forwarding.add(key)) return@action
            try {
                var first = submit
                var retry = 500L
                while (true) {
                    val progress = try {
                        api.advance(plan, submit = first)
                    } catch (error: AccountFailure) {
                        if (error.status !in listOf(429, 503)) throw error
                        retry = maxOf(retry, (error.retryAfterSeconds ?: 1L).coerceIn(1L, 86400L) * 1000L)
                        null
                    } catch (e: com.composeim.protocol.InvalidFrame) { throw e }
                    catch (_: java.io.IOException) { null }
                    first = false
                    if (progress?.complete == true) {
                        state.update { it.copy(forwards = it.forwards.filterNot { job -> job.operation == key }.toPersistentList(),
                            forwardProgress = (it.forwardProgress - key).toPersistentMap()) }
                        if (progress.sent > 0) feed.refresh()
                        notice(if (progress.sent == progress.items.size) "已转发 ${progress.sent} 条"
                            else "转发成功 ${progress.sent} 条，失败 ${progress.rejected} 条，取消 ${progress.cancelled} 条")
                        break
                    }
                    if (progress != null) state.update { it.copy(forwardProgress =
                        (it.forwardProgress + (key to progress)).toPersistentMap()) }
                    delay(maxOf(retry, progress?.retryAfterMillis ?: 0L))
                    retry = minOf(15000L, retry * 2)
                }
            } finally {
                forwarding.remove(key)
            }
        }
    }

    private val favoriteWrites = Mutex()

    fun save(room: UUID, message: RoomMessage) {
        retryFavorites(FavoriteSource(room, message.id, message.revision))
    }

    fun retryFavorites(source: FavoriteSource? = null, discard: UUID? = null, remove: UUID? = null) {
        action { client, id, feed ->
            favoriteWrites.withLock {
                val queue = FavoriteOutbox(getApplication(), id)
                suspend fun publish(): List<PendingFavorite> {
                    val rows = queue.pending().toPersistentList()
                    val removing = queue.removals().toPersistentSet()
                    ensureActiveAccount(id)
                    state.update { it.copy(pendingFavorites = rows, removingFavorites = removing) }
                    return rows
                }
                if (discard != null) {
                    queue.discardRejected(discard)
                    publish()
                    return@withLock
                }
                if (remove != null) queue.enqueueRemoval(remove)
                val requested = source?.let { queue.enqueue(it) }
                val rows = publish()
                if (requested?.failed == true) {
                    notice("原消息已变化或不可用")
                    return@withLock
                }
                val api = client.favorites(id)
                for (target in state.value.removingFavorites) {
                    try {
                        queue.remove(api, target)
                    } catch (error: Exception) {
                        if (error is CancellationException) throw error
                        notice("取消收藏待同步，可在收藏页重试")
                        return@withLock
                    }
                    favoriteJob?.cancel()
                    state.update { it.copy(savedDetail = it.savedDetail?.takeUnless { row -> row.id == target },
                        saved = it.saved.filterNot { row -> row.id == target }.toPersistentList(),
                        savedLoading = false) }
                    publish()
                    feed.refresh()
                }
                for (item in rows.filterNot { it.failed }) {
                    val saved = try {
                        queue.deliver(api, item)
                    } catch (error: Exception) {
                        if (error is CancellationException) throw error
                        notice("收藏待同步，可在收藏页重试")
                        return@withLock
                    }
                    publish()
                    if (saved != null) {
                        feed.refresh()
                        if (requested == item) notice("已收藏")
                    } else if (requested == item) notice("原消息已变化、不可用或过大")
                }
            }
        }
    }

    fun removeFavorite(item: Favorite) = retryFavorites(remove = item.id)

    private val editWrites = Mutex()
    private var delayedEdit: Job? = null

    private suspend fun refreshEdits(room: UUID, feed: MessagingClient): List<SavedMessageEdit> {
        val saved = feed.history.savedEdits(room).toPersistentList()
        val withdrawals = feed.history.pendingWithdrawals(room).toPersistentList()
        state.update { if (it.selected == room) it.copy(savedEdits = saved, withdrawals = withdrawals) else it }
        return saved
    }

    fun editMessage(room: UUID, row: RoomMessage) = openEdit(room, row.id, row)
    fun resumeEdit(room: UUID, message: UUID) = openEdit(room, message, null)

    private fun openEdit(room: UUID, message: UUID, original: RoomMessage?) {
        action { _, id, feed ->
            editWrites.withLock {
                val saved = refreshEdits(room, feed).find { it.message == message }
                val current = state.value
                if (current.selected != room || current.messageEdit != null ||
                    current.rooms.none { it.entry.room == room && it.status is ConversationStatus.Ready }) return@withLock
                if (current.withdrawals.any { it.message == message }) {
                    notice("请先核对撤回结果")
                    return@withLock
                }
                val row = current.messages.find { it.id == message }
                if (row != null && (row.sender != id.user || row.withdrawn)) return@withLock
                val draft = when {
                    saved != null -> MessageEditDraft(message, saved.revision, saved.text, saved.pending)
                    original != null && original.sender == id.user && row != null && original.text.isNotEmpty() ->
                        MessageEditDraft(message, original.revision, original.text)
                    else -> return@withLock
                }
                state.update { it.copy(messageEdit = draft) }
                if (row == null) locate(room, message)
            }
        }
    }

    fun reloadEdit(draft: MessageEditDraft) {
        val current = state.value
        if (current.messageEdit !== draft || draft.pending != null) return
        val row = current.messages.find { it.id == draft.message && !it.withdrawn } ?: return
        val room = current.selected ?: return
        state.update { it.copy(messageEdit = MessageEditDraft(row.id, row.revision, row.text)) }
        discardEdit(room, row.id)
    }

    fun editText(text: String) {
        val current = state.value
        val room = current.selected ?: return
        val draft = current.messageEdit ?: return
        if (draft.pending != null) return
        val next = draft.copy(text = text, error = null)
        state.update { it.copy(messageEdit = next) }
        delayedEdit?.cancel()
        delayedEdit = action { _, _, feed ->
            delay(180)
            editWrites.withLock {
                if (state.value.messageEdit === next) persistDraft(feed, room, next)
            }
        }
    }

    private suspend fun persistDraft(feed: MessagingClient, room: UUID, draft: MessageEditDraft) {
        if (draft.bytes == null) return
        feed.saveEdit(room, SavedMessageEdit(draft.message, draft.revision, draft.text))
    }

    private fun flushMessageEdit(room: UUID) {
        val draft = state.value.messageEdit ?: return
        if (state.value.selected != room || draft.pending != null) return
        delayedEdit?.cancel()
        action { _, _, feed -> editWrites.withLock { persistDraft(feed, room, draft) } }
    }

    private fun discardEdit(room: UUID, message: UUID) {
        delayedEdit?.cancel()
        action { _, _, feed ->
            editWrites.withLock {
                feed.history.discardEdit(room, message)
                refreshEdits(room, feed)
            }
        }
    }

    fun cancelEdit() {
        val current = state.value
        val draft = current.messageEdit ?: return
        val room = current.selected ?: return
        if (draft.saving) return
        state.update { it.copy(messageEdit = null) }
        if (draft.pending == null) discardEdit(room, draft.message)
    }

    fun saveEdit() {
        action { client, id, feed ->
            val snapshot = state.value
            val room = snapshot.selected ?: return@action
            val draft = snapshot.messageEdit ?: return@action
            val row = snapshot.messages.find { it.id == draft.message }
            val conversation = snapshot.rooms.find { it.entry.room == room } ?: return@action
            if (!snapshot.online || draft.saving || conversation.status !is ConversationStatus.Ready ||
                row?.withdrawn == true) return@action
            val command = draft.pending ?: run {
                if (snapshot.sendingRestrictedInGroup == room || !conversation.details.allowsSending ||
                    row == null || row.sender != id.user || !draft.canSubmit(row)) return@action
                Mutation(id.user, room, row.id, draft.revision, MessageChange.Edit(draft.text.trim()))
            }
            val saving = draft.copy(saving = true, pending = command, error = null)
            if (!state.compareAndSet(snapshot, snapshot.copy(messageEdit = saving))) return@action
            delayedEdit?.cancel()
            fun finish(next: MessageEditDraft?) {
                state.update { if (it.messageEdit === saving) it.copy(messageEdit = next) else it }
            }
            var staged = draft.pending != null
            try {
                if (!staged) editWrites.withLock {
                    staged = feed.saveEdit(room, SavedMessageEdit(draft.message, draft.revision, draft.text, command))
                    if (!staged) {
                        finish(draft.copy(error = "无法保存编辑请求，请检查最新消息。"))
                        return@action
                    }
                }
                val api = client.mutations(id)
                val result = if (draft.pending == null) api.submit(command) else api.recover(command, closeIfAbsent = true)
                editWrites.withLock { feed.history.resolveEdit(command, result) }
                when (result) {
                    is MutationResult.Committed -> finish(null)
                    is MutationResult.Rejected -> finish(draft.copy(pending = null, error = "编辑未生效，请核对最新消息后重试。"))
                    MutationResult.Pending -> finish(saving.copy(saving = false))
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                finish(if (staged) saving.copy(saving = false) else draft.copy(error = "无法保存编辑请求，请重试。"))
            } finally {
                editWrites.withLock { refreshEdits(room, feed) }
            }
            feed.refresh()
        }
    }

    private val withdrawing = mutableSetOf<UUID>()

    fun withdraw(room: UUID, message: RoomMessage) {
        val current = state.value
        val id = current.id ?: return
        if (current.selected != room || message.sender != id.user || message.withdrawn) return
        if (current.withdrawals.any { it.message == message.id }) {
            notice("请先核对撤回结果")
            return
        }
        if (current.savedEdits.any { it.message == message.id && it.pending != null }) {
            notice("请先核对消息编辑")
            return
        }
        runWithdrawal(Mutation(id.user, room, message.id, message.revision, MessageChange.Withdraw), false)
    }

    fun checkWithdrawal(command: Mutation) {
        if (command in state.value.withdrawals) runWithdrawal(command, true)
    }

    private fun runWithdrawal(command: Mutation, recover: Boolean) {
        action { _, id, feed ->
            val room = command.room
            if (command.actor != id.user || state.value.selected != room || !withdrawing.add(command.message)) return@action
            fun feedback(text: String) {
                state.update { if (it.selected == room && it.id == id) it.copy(notice = text) else it }
            }
            try {
                when (feed.withdraw(command, recover)) {
                    is MutationResult.Committed -> if (recover) feedback("消息已撤回")
                    is MutationResult.Rejected -> feedback("撤回未生效，请核对最新消息后重试。")
                    MutationResult.Pending -> feedback("撤回结果待核对")
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                feedback(if (command in feed.history.pendingWithdrawals(room)) "撤回结果待核对" else "请检查最新消息和待确认的操作")
            } finally {
                withdrawing.remove(command.message)
                feed.refresh()
                editWrites.withLock { refreshEdits(room, feed) }
            }
        }
    }

    private fun manageDevices(task: suspend (Devices) -> Unit) {
        action { client, id, _ ->
            if (state.value.devicesBusy) return@action
            state.update { it.copy(devicesBusy = true) }
            val api = client.devices(id)
            try {
                task(api)
            } finally {
                try {
                    val pending = api.pending()
                    state.update { it.copy(pendingRevocation = pending) }
                } finally { state.update { it.copy(devicesBusy = false) } }
            }
        }
    }

    private suspend fun loadDevices(api: Devices) {
        val sessions = api.list().toPersistentList()
        state.update { it.copy(devices = sessions) }
    }

    fun devices() = manageDevices { api ->
        val pending = api.pending()
        if (pending != null) {
            try { finishRevocation(api, pending, queryOnly = true) }
            catch (_: java.io.IOException) { notice("上次退出请求尚未确认，请继续核对") }
        }
        loadDevices(api)
    }

    private suspend fun finishRevocation(api: Devices, command: DeviceRevocation, queryOnly: Boolean = false) {
        val success = if (queryOnly) api.revoke(command, recover = true)
        else try { api.revoke(command) }
        catch (_: java.io.IOException) { api.revoke(command, recover = true) }
        if (success) {
            state.update { old -> old.copy(devices = old.devices.filterNot { it.device in command.targets }.toPersistentList()) }
        }
        notice(if (success) "设备已退出" else "未能退出设备，请刷新后重新确认")
    }

    fun retryRevocation() = manageDevices { api ->
        val pending = api.pending() ?: return@manageDevices
        finishRevocation(api, pending)
        loadDevices(api)
    }

    fun revoke(observed: List<DeviceSession>, all: Boolean) = manageDevices { api ->
        if (observed.isEmpty() || observed.any { it.current } || api.pending() != null) return@manageDevices
        val command = if (all) api.prepareAll(observed.map { it.device }.toSet())
            else api.prepare(observed.single().device)
        if (command == null) notice("设备列表已变化，请重新确认")
        else finishRevocation(api, command)
        loadDevices(api)
    }

    private fun mergePreferences(id: Identity, items: List<PreferenceSnapshot>) {
        if (items.isEmpty()) return
        state.update { old ->
            if (old.id != id) return@update old
            val latest = old.preferences.associateBy { it.setting.kind }.toMutableMap()
            for (item in items) {
                val kind = item.setting.kind
                if (item.user == id.user && item.revision > (latest[kind]?.revision ?: -1L)) latest[kind] = item
            }
            old.copy(preferences = PreferenceKind.entries.mapNotNull(latest::get).toPersistentList())
        }
    }

    fun preferences() {
        action { client, id, _ ->
            val api = client.preferences(id)
            for (kind in PreferenceKind.entries) mergePreferences(id, listOf(api.read(kind)))
        }
    }

    fun setPreference(snapshot: PreferenceSnapshot, value: PrivacySetting) {
        val current = state.value
        if (!current.online || value.kind in current.pendingPreferences || snapshot !in current.preferences) return
        confirmPreference(PreferenceChange(snapshot, value), submit = true)
    }

    fun retryPreference(kind: PreferenceKind) {
        action { client, id, _ ->
            val work = client.preferences(id).pending().singleOrNull { it.change.setting.kind == kind }
            if (work != null) confirmPreference(work.change, submit = false)
        }
    }

    private fun confirmPreference(command: PreferenceChange, submit: Boolean) {
        val kind = command.setting.kind
        action { client, id, feed ->
            if (kind in state.value.savingPreferences || id.user != command.previous.user) return@action
            state.update { it.copy(savingPreferences = it.savingPreferences.toPersistentSet().add(kind)) }
            val api = client.preferences(id)
            try {
                if (submit) {
                    api.enqueue(command)
                    feed.refresh()
                }
                state.update { it.copy(pendingPreferences = it.pendingPreferences.toPersistentSet().add(kind)) }
                for (attempt in 0..3) {
                    try {
                        val updated = if (submit && attempt == 0) api.update(command) else api.resume(command)
                        mergePreferences(id, listOf(updated))
                        break
                    } catch (failure: PreferenceRejected) {
                        if (failure.reason == "fingerprintConflict") {
                            notice("设置操作编号冲突，无法确认结果")
                        } else {
                            mergePreferences(id, listOf(api.read(kind)))
                            notice(if (failure.reason == "closed") "设置操作已过期，未生效" else "设置未保存，已刷新")
                        }
                        break
                    } catch (failure: Exception) {
                        if (failure is CancellationException) throw failure
                        val wait = when (failure) {
                            is PreferenceDeferred -> failure.retryAtMillis - System.currentTimeMillis()
                            is java.io.IOException -> 1000L shl attempt
                            is AccountFailure -> if (failure.status in 500..599 || failure.status in setOf(408, 429))
                                1000L shl attempt else throw failure
                            else -> throw failure
                        }
                        if (attempt == 3 || !feed.state.value.online) break
                        delay(wait.coerceAtLeast(1))
                    }
                }
            } finally {
                feed.refresh()
                state.update { it.copy(savingPreferences = it.savingPreferences.toPersistentSet().remove(kind)) }
                val pending = api.pending().any { it.change.setting.kind == kind }
                state.update {
                    val keys = it.pendingPreferences.toPersistentSet()
                    it.copy(pendingPreferences = if (pending) keys.add(kind) else keys.remove(kind))
                }
            }
        }
    }

    suspend fun avatar(display: ProfileResult.Visible): android.graphics.Bitmap? {
        val id = state.value.id ?: return null
        val bytes = account?.resources(id)?.avatar(display) ?: return null
        return avatarBitmap(128) { bytes.inputStream() }.takeIf { state.value.id == id && display.profile != null }
    }

    fun setAvatar(revision: Long, image: ByteArray?) {
        if (state.value.savingPhoto) return
        action { client, id, _ ->
            if (state.value.profile?.revision != revision) return@action notice("资料已变化，请重试")
            state.update { it.copy(savingPhoto = true) }
            try {
                val profiles = client.profiles(id)
                // Avoid uploading an obsolete crop. The mutation still checks the revision after upload.
                if (image != null) {
                    val latest = profiles.own()
                    if (latest.revision != revision) {
                        state.updateProfile(latest)
                        return@action notice("资料已变化，请重试")
                    }
                }
                val change = if (image == null) AvatarChange.Remove else AvatarChange.Set(client.resources(id).uploadAvatar(image))
                val result = profiles.update(ProfileChange(id.user, revision, avatar = change))
                state.updateProfile(profiles.own())
                notice(if (result is ProfileOutcome.Updated) "头像已更新" else "资料已变化，请重试")
            } finally {
                state.update { if (it.id == id) it.copy(savingPhoto = false) else it }
            }
        }
    }

    fun rename(name: String) {
        action { client, id, _ ->
            val previous = state.value.profile ?: return@action
            val profiles = client.profiles(id)
            val result = profiles.update(ProfileChange(id.user, previous.revision, name))
            state.updateProfile(profiles.own())
            notice(if (result is ProfileOutcome.Updated) "已保存" else "资料已更新，请重试")
        }
    }
    fun conversation(room: UUID, details: ConversationDetails) {
        if (room in state.value.pendingConversations) return
        saveConversation(ConversationChange(room, details.pinned, details.archived, details.muteUntilMillis, details.revision),
            retry = false)
    }

    fun retryConversation(room: UUID) {
        state.value.pendingConversations[room]?.let { saveConversation(it, retry = true) }
    }

    private fun saveConversation(change: ConversationChange, retry: Boolean) {
        action { _, _, feed ->
            val room = change.room
            if (room in state.value.savingConversations) return@action
            state.update { it.copy(savingConversations = it.savingConversations.toPersistentSet().add(room)) }
            try {
                for (attempt in 0..3) {
                    if (retry || attempt > 0) {
                        if (!feed.state.value.online || feed.pendingConversations.value[room] != change) break
                    }
                    try {
                        val accepted = if (!retry && attempt == 0) feed.change(change) else feed.resumeConversation(change)
                        if (!accepted) notice("会话设置已过期或发生冲突，正在刷新")
                        break
                    } catch (_: ConversationIdentityConflict) {
                        notice("会话操作编号冲突，无法确认结果")
                        break
                    } catch (failure: Exception) {
                        if (failure is CancellationException) throw failure
                        val seconds = when (failure) {
                            is com.composeim.protocol.InvalidFrame -> throw failure
                            is com.composeim.network.ServerFailure -> if (failure.retryable) failure.retryAfterSeconds else throw failure
                            is AccountFailure -> if (failure.status in 500..599 || failure.status in setOf(408, 429))
                                failure.retryAfterSeconds ?: 0L else throw failure
                            is java.io.IOException -> 0L
                            else -> throw failure
                        }
                        if (attempt == 3 || !feed.state.value.online) break
                        delay(maxOf(1L shl attempt, seconds.coerceAtMost(86400)) * 1000)
                    }
                }
            } finally {
                state.update { it.copy(savingConversations = it.savingConversations.toPersistentSet().remove(room)) }
            }
        }
    }

    fun createGroup(title: String, members: List<UUID>) {
        creator?.apply {
            edit(title, "", members.toPersistentSet())
            submit(openOnSuccess = true)
        }
    }

    private var shelf: StickerShelf? = null

    private suspend fun syncStickers(library: StickerShelf, notify: Boolean = false) {
        try { library.refresh() }
        catch (cancel: CancellationException) { throw cancel }
        catch (_: Exception) {
            if (notify) notice("表情包同步失败，重新打开面板可重试")
        }
    }

    fun refreshStickers() = action { _, _, _ -> syncStickers(checkNotNull(shelf), true) }

    fun saveSticker(room: UUID, message: UUID, media: UUID) = action { _, _, _ ->
        checkNotNull(shelf).save(room, message, media)
        notice("已添加到表情包")
    }

    fun addSticker(uri: android.net.Uri) = action { _, _, _ ->
        try { checkNotNull(shelf).add(uri) }
        catch (_: IllegalArgumentException) { notice("请选择不超过 10 MB 的有效图片，最多收藏 500 张") }
    }

    fun changeSticker(item: Sticker, words: List<String>? = null, delete: Boolean = false) = action { _, _, _ ->
        val library = checkNotNull(shelf)
        library.change(item.id, words, delete)
        syncStickers(library, true)
    }

    suspend fun stickerPreview(item: Sticker): DisplayImage? {
        val library = shelf ?: return null
        return withContext(Dispatchers.IO) { library.withFile(item) { it.displayImage(220, item.type.startsWith("image/gif")) } }
            ?.takeIf { shelf === library }
    }

    fun sendSticker(room: UUID, item: Sticker, queued: () -> Unit) = action { _, id, feed ->
        if (room in uploading || state.value.sendingRestrictedInGroup == room || state.value.rooms.any { it.entry.room == room && !it.details.allowsSending }) return@action
        uploading[room] = currentCoroutineContext().job
        state.update { it.copy(activeUploads = it.activeUploads.add(room)) }
        try {
            val library = checkNotNull(shelf)
            val source = library.importSource(item)
            if (state.value.sendingRestrictedInGroup == room) return@action
            if (source != null) {
                val job = feed.attachmentCopies.enqueue(source, room)
                state.update { it.copy(copies = (it.copies + job).distinctBy { task -> task.id }.toPersistentList()) }
                schedule(id)
                resumeCopy(job, queued = queued)
                return@action
            }
            val sent = library.withFile(item) { file ->
                val ext = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(item.type) ?: "jpg"
                val upload = AttachmentUpload(room, "sticker.$ext", item.type,
                    previews = withContext(Dispatchers.IO) { file.imagePreviews() })
                if (state.value.sendingRestrictedInGroup == room) return@withFile false
                library.track(item, upload)
                feed.sendAttachment(upload, file) { _, _ -> }
                true
            }
            if (!sent) return@action
            if (background) schedule(id)
            queued()
        } finally {
            uploading.remove(room)
            state.update { it.copy(activeUploads = it.activeUploads.remove(room)) }
        }
    }

    fun pauseUpload(room: UUID) {
        uploading[room]?.cancel()
    }

    fun upload(room: UUID, uri: android.net.Uri?, automatic: Boolean = false, voice: VoiceClip? = null,
        handles: String = "", originalVideo: Boolean = false, onImported: () -> Unit = {}, expected: UUID? = null, progress: (Long, Long) -> Unit) = action { client, id, feed ->
        if (room in uploading || state.value.sendingRestrictedInGroup == room) return@action
        uploading[room] = currentCoroutineContext().job
        state.update { it.copy(activeUploads = it.activeUploads.add(room)) }
        val draft = AttachmentDraft(getApplication(), id, room)
        try {
            val command = when {
                automatic -> draft.scheduled() ?: return@action
                voice != null -> draft.recording(voice)
                uri == null -> checkNotNull(draft.pending())
                else -> {
                    val targets = mentions(client, id, room, handles) ?: return@action
                    draft.import(uri, targets, originalVideo).also { onImported() }
                }
            }
            if (expected != null && command.operation != expected) return@action
            if (state.value.selected == room) state.update { it.copy(attachment = command.name) }
            if (state.value.sendingRestrictedInGroup == room) {
                draft.pause()
                return@action
            }
            if (background && !automatic) {
                schedule(id)
                draft.resume(command)
            }
            feed.sendAttachment(command, draft.input, draft.mentions(), progress)
            draft.clear()
            if (state.value.selected == room) state.update { it.copy(attachment = null) }
        } catch (cancel: CancellationException) {
            if (background && owner?.isActive == true) withContext(NonCancellable) { draft.pause() }
            throw cancel
        } catch (failure: Exception) {
            if (failure.stopsUpload()) draft.pause()
            throw failure
        } finally {
            uploading.remove(room)
            state.update { it.copy(activeUploads = it.activeUploads.remove(room)) }
        }
    }

    /**
     * Imports 1..10 picked photos (generating ThumbHash + 320px/1280px previews),
     * uploads them with bounded concurrency, and sends ONE single multi-image message
     * (optionally carrying caption text, reply target, and mentions) aligned with iOS.
     */
    fun uploadPhotos(
        room: UUID,
        uris: List<android.net.Uri>,
        draft: MessageDraft = MessageDraft(),
        reply: UUID? = null,
        onSent: () -> Unit = {},
        progress: (Long, Long) -> Unit,
    ) = action { client, id, feed ->
        val capped = uris.distinct().take(10)
        if (capped.isEmpty() || room in uploading || state.value.sendingRestrictedInGroup == room) return@action
        val book = memory
        val version = book?.version(room, draft)
        uploading[room] = currentCoroutineContext().job
        state.update { it.copy(activeUploads = it.activeUploads.add(room)) }
        val batchDir = java.io.File(getApplication<Application>().cacheDir, "multi-upload-${UUID.randomUUID()}")
        try {
            val targets = mentions(client, id, room, draft.handles) ?: return@action
            if (state.value.sendingRestrictedInGroup == room) return@action
            val resolver = getApplication<Application>().contentResolver
            val prepared = withContext(Dispatchers.IO) {
                batchDir.mkdirs()
                capped.mapIndexed { index, uri ->
                    ensureActive()
                    val name = resolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null }
                        ?.takeIf { it.isNotBlank() }
                        ?: "photo_${index + 1}.jpg"
                    val rawType = resolver.getType(uri)?.takeIf { it.startsWith("image/") } ?: "image/jpeg"
                    val file = java.io.File(batchDir, "item-$index.bin")
                    checkNotNull(resolver.openInputStream(uri)).use { src ->
                        file.outputStream().use { dst ->
                            val buffer = ByteArray(65536)
                            var total = 0L
                            while (true) {
                                ensureActive()
                                val count = src.read(buffer)
                                if (count < 0) break
                                total += count
                                require(total <= 256L * 1024 * 1024)
                                dst.write(buffer, 0, count)
                            }
                            require(total > 0L)
                            dst.fd.sync()
                        }
                    }
                    val previews = runCatching { file.imagePreviews() }.getOrNull()
                    AttachmentUpload(room, name, rawType, previews = previews) to file
                }
            }
            if (state.value.sendingRestrictedInGroup == room) return@action
            if (background) schedule(id)
            if (book != null && version != null && (draft.text.isNotEmpty() || draft.reply != null || draft.handles.isNotEmpty())) {
                book.enqueue(room, version) {
                    feed.sendAttachments(
                        room = room,
                        items = prepared,
                        text = draft.text,
                        reply = reply,
                        spans = draft.outgoing(),
                        mentions = targets,
                        draftVersion = version,
                        progress = progress,
                    )
                }
            } else {
                feed.sendAttachments(
                    room = room,
                    items = prepared,
                    text = draft.text,
                    reply = reply,
                    spans = draft.outgoing(),
                    mentions = targets,
                    progress = progress,
                )
            }
            onSent()
        } finally {
            withContext(NonCancellable + Dispatchers.IO) { batchDir.deleteRecursively() }
            uploading.remove(room)
            state.update { it.copy(activeUploads = it.activeUploads.remove(room)) }
        }
    }

    fun discardUpload(room: UUID, expected: UUID? = null): Job? {
        return action { _, id, _ ->
            if (room in uploading) return@action
            uploading[room] = currentCoroutineContext().job
            try {
                val draft = AttachmentDraft(getApplication(), id, room)
                if (expected != null && draft.pending()?.operation != expected) return@action
                draft.clear()
                if (state.value.selected == room) state.update { it.copy(attachment = null) }
            } finally { uploading.remove(room) }
        }
    }

    private val thumbnailReads = Semaphore(3)

    suspend fun thumbnail(room: UUID, message: UUID, media: UUID, large: Boolean = false): android.graphics.Bitmap? {
        val id = state.value.id ?: return null
        val client = account ?: return null
        fun visible() = state.value.let { now ->
            now.id == id && now.selected == room &&
                now.messages.any { it.id == message && !it.withdrawn && media in it.media }
        }
        val created = state.value.messages.firstOrNull { it.id == message }?.createdAtMillis ?: return null
        val fresh = System.currentTimeMillis() - created in -120000..120000
        // 新发多图消息由发送端后台逐张上传衍生预览，拉长退避间隔既覆盖慢网上传窗口，又避免短时间 404 刷爆服务端限流。
        val delays = if (fresh) listOf(1000L, 2200L, 4500L, 8000L, 12000L) else listOf(600L, 1500L, 3500L)
        val retryableStatuses = setOf(404, 409, 429, 500, 502, 503, 504)
        var lastNotReady = false
        suspend fun fetchAndDecode(useLarge: Boolean): android.graphics.Bitmap? {
            val edge = if (useLarge) 1280 else 320
            Resources.awaitCooldown()
            val data = thumbnailReads.withPermit { client.resources(id).preview(room, message, media, useLarge) }
            return withContext(Dispatchers.Default) {
                val options = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                android.graphics.BitmapFactory.decodeByteArray(data, 0, data.size, options)
                val allowedTypes = setOf("image/jpeg", "image/png", "image/webp")
                if (options.outMimeType !in allowedTypes || options.outWidth !in 1..edge || options.outHeight !in 1..edge) {
                    return@withContext null
                }
                android.graphics.BitmapFactory.decodeByteArray(data, 0, data.size)
            }
        }
        for (attempt in 0..delays.size) {
            if (!visible()) return null
            try {
                val bitmap = fetchAndDecode(large)
                if (bitmap != null) return bitmap.takeIf { visible() }
                return null
            } catch (cancel: CancellationException) {
                throw cancel
            } catch (failure: AccountFailure) {
                if (failure.status == 404 || failure.status == 409) lastNotReady = true
                if (attempt >= delays.size || failure.status !in retryableStatuses) break
                val retry = failure.retryAfterSeconds ?: 0
                val maxWaitSeconds = if (failure.status == 429) 65 else 5
                if (retry > maxWaitSeconds) break
                delay(maxOf(delays[attempt], retry * 1000L))
            } catch (_: java.io.IOException) {
                if (attempt >= delays.size) break
                delay(delays[attempt])
            } catch (_: Exception) {
                return null
            }
        }
        // 若 320px 缩略图仍未就绪但 1280px 大图预览已可用，降级读取 1280px 避免永久停留在模糊占位。
        if (!large && lastNotReady && visible()) {
            try {
                return fetchAndDecode(useLarge = true)?.takeIf { visible() }
            } catch (cancel: CancellationException) {
                throw cancel
            } catch (_: Exception) {
                return null
            }
        }
        return null
    }

    private var voiceHistory: VoiceHistory? = null

    fun heard(message: UUID, file: ChatFile? = null) = action { _, id, feed ->
        if (message in state.value.heard) return@action
        val row = if (file == null) state.value.messages.find { it.id == message } else {
            feed.history.checkFileAccess(file)
            val before = file.sequence.takeIf { it < Long.MAX_VALUE }?.plus(1)
            feed.history.messages(file.room, before, 1).singleOrNull()?.takeIf {
                it.id == message && it.sequence == file.sequence && file.media in it.media
            }
        }
        if (row == null || row.withdrawn || row.sender == id.user || runtime !== feed) return@action
        val heard = voiceHistory?.snapshot(message) ?: return@action
        state.update { it.copy(heard = heard) }
    }

    suspend fun downloadForPlayback(room: UUID, message: UUID, media: UUID, output: java.io.OutputStream) {
        val id = checkNotNull(state.value.id)
        fun visible() = state.value.let { ui ->
            ui.id == id && ui.selected == room && ui.messages.any { it.id == message && !it.withdrawn && media in it.media }
        }
        check(visible())
        checkNotNull(account).resources(id).downloadTo(room, message, media, { _, _ -> check(visible()) }) { output }
        check(visible())
    }

    suspend fun downloadSavedForPlayback(item: Favorite, file: SavedAttachment, output: java.io.OutputStream) {
        resourcesFor(item, file).downloadFavoriteTo(item.id, file.media) { output }
        resourcesFor(item, file)
    }

    suspend fun playbackSource(room: UUID, message: UUID, media: UUID): android.media.MediaDataSource {
        val id = checkNotNull(state.value.id)
        check(state.value.selected == room)
        return checkNotNull(account).resources(id).playback(room, message, media)
    }

    suspend fun originalImage(room: UUID, message: UUID, media: UUID,
        progress: (Long, Long) -> Unit): DisplayImage? {
        val id = state.value.id ?: return null
        val client = account ?: return null
        fun visible() = state.value.let { now -> now.id == id && now.selected == room &&
            now.messages.any { it.id == message && !it.withdrawn && media in it.media } }
        if (!visible()) return null
        val gif = state.value.messages.find { it.id == message }?.attachments?.get(media)?.type?.startsWith("image/gif") == true
        return withContext(Dispatchers.IO) {
            val file = java.io.File.createTempFile("preview-", ".tmp", getApplication<Application>().cacheDir)
            try {
                DownloadNetwork(getApplication(), id).checkRequest()
                client.resources(id).downloadTo(room, message, media, progress) { file.outputStream() }
                ensureActive()
                file.displayImage(if (gif) 1280 else 2048, gif)?.takeIf { visible() }
            } finally {
                file.delete()
            }
        }
    }

    fun cancelDownload(room: UUID) {
        downloading[room]?.cancel()
    }

    fun download(save: DocumentSave, progress: (Long, Long) -> Unit) = saveDocument(save, false, progress)

    private fun saveDocument(save: DocumentSave, resume: Boolean, progress: (Long, Long) -> Unit) = action { client, id, feed ->
        val room = save.room
        if (room in downloading) return@action
        downloading[room] = currentCoroutineContext().job
        state.update { it.copy(activeDownloads = it.activeDownloads.add(room)) }
        val queue = DownloadQueue(getApplication(), id)
        try {
            if (resume && save !in queue.pending()) return@action
            if (!resume) feed.history.checkFileAccess(save.room, save.message, save.media)
            if (background && !resume) {
                queue.pending().filter { it.room == room }.forEach { queue.remove(it) }
                schedule(id)
            }
            val retained = resume || (background && queue.retain(save))
            queue.copy(client, save, retained, progress)
            notice("附件已保存")
        } catch (cancel: CancellationException) {
            if (background && owner?.isActive == true) queue.remove(save)
            throw cancel
        } finally {
            downloading.remove(room)
            state.update { it.copy(activeDownloads = it.activeDownloads.remove(room)) }
        }
    }

    // Main.immediate may deliver the initial identity before the constructor returns.
    // Keep startup after every field used by restoration and session observers.
    init {
        viewModelScope.launch {
            if (background) DeliveryJobs.attach(viewModelScope.coroutineContext.job, ::resumePending)
            try {
                account?.restore()
            } catch (e: Exception) {
                report(e)
            }
            if (account == null) state.value = ClientState(starting = false, notice = "此构建尚未配置服务地址")
            else account.identity.collect { id ->
                val previousId = state.value.id
                imagePipelineInstance?.clearMemoryCache()
                if (previousId != null && previousId.user != id?.user) {
                    imagePipelineInstance?.clearDiskCache(previousId.user)
                } else if (id == null) {
                    imagePipelineInstance?.clearDiskCache(null)
                }
                creator = null
                names = null
                invitations = null
                owner?.cancelAndJoin()
                if (background) state.value.id?.takeIf { it != id }?.let { previous ->
                    guarded {
                        val downloads = DownloadQueue(app, previous)
                        downloads.pending().forEach { downloads.remove(it) }
                    }
                }
                alerts?.clear()
                alerts = null
                if (id == null) {
                    if (background) DeliveryJobs.clear(getApplication())
                    openAlert = null
                    getApplication<Application>().getSystemService(android.app.NotificationManager::class.java).cancelAll()
                }
                if (background && id != null) AttachmentDraft.cleanInterruptedImports(app, id)
                voiceHistory = null
                shelf = null
                runtime = null
                directProfiles = null
                val previousMemory = memory
                memory = null
                oldestVisible = null
                val restoring = id?.let { ChatMemory(MessageOutbox(app, it)) }
                if (previousMemory != null) {
                    state.value = ClientState()
                    guarded { previousMemory.clear() }
                }
                if (restoring != null) guarded { restoring.restore() }
                if (account.identity.value != id) return@collect
                memory = restoring
                sending.clear()
                uploading.clear()
                copying.clear()
                forwarding.clear()
                // Keep NavDisplay unmounted until its restored top entry is known.
                pendingRoom = task?.restoreChat(id)
                state.value = ClientState(starting = pendingRoom != null, id = id, sessionRejected = id == null && account.sessionRejected,
                    notice = state.value.notice.takeIf { state.value.starting })
                if (id != null) {
                    initialContact?.let { handle -> state.update { it.copy(incomingContact = handle) } }
                    initialContact = null
                    start(account, id)
                }
            }
        }
    }
}
