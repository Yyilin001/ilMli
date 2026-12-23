package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import java.net.URL
import com.composeim.protocol.generated.Envelope
import java.io.IOException
import java.security.KeyStore
import java.security.cert.CertificateFactory
import java.util.Base64
import java.util.UUID
import javax.net.ssl.TrustManagerFactory
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

/** Run via tools/native-account.py. Only the disposable loopback CA is trusted by this client. */
class NativeGatewayTest {
    @Test fun issueRestoreRefreshConnectRevoke() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("loopbackCA"))
        val tls = fixtureHttpTrust(args)
        val name = UUID.randomUUID().toString().replace("-", "").take(18)
        val password = UUID.randomUUID().toString()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        val gateway = RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), fixtureTrust(args))
        fun client() = AccountClient(CredentialVault(context, name), AccountHttp(base, tls), gateway)
        val first = client()
        val id = first.signIn("user_$name", password, Registration("im$name", "Android 测试"))
        val restored = client()
        assertEquals(id, restored.restore())
        val prior = restored.token(id)
        assertTrue(prior != restored.token(id, prior))
        val peer = AccountClient(CredentialVault(context, "peer$name"), AccountHttp(base, tls), gateway)
        val other = peer.signIn("peer_$name", password, Registration("to$name", "联系人测试"))
        val resolved = restored.profiles(id).resolve("@TO$name").current
        assertEquals(other.user, resolved?.id)
        val sender = restored.contacts(id)
        val receiver = peer.contacts(other)
        val invite = sender.prepare(sender.state(other.user), ContactAction.REQUEST)
        sender.change(invite)
        val pending = receiver.state(id.user)
        assertEquals(id.user, pending.requestedBy)
        receiver.change(receiver.prepare(pending, ContactAction.ACCEPT))
        val profiles = restored.profiles(id)
        val original = profiles.own()
        assertEquals("Android 测试", original.displayName)
        val rename = ProfileChange(id.user, original.revision, "  新名字 e\u0301  ")
        val changed = profiles.update(rename) as ProfileOutcome.Updated
        assertEquals("新名字 é", profiles.own().displayName)
        val recovered = profiles.recover(rename) as ProfileOutcome.Updated
        assertEquals(changed.revision, recovered.revision)
        val stale = profiles.update(ProfileChange(id.user, original.revision, "过期修改"))
        assertEquals(ProfileOutcome.Rejected("revisionConflict"), stale)
        val contact = profiles.contacts(listOf(other.user)).getValue(other.user) as ProfileResult.Visible
        assertEquals("联系人测试", contact.name)
        verifyAvatar(restored, id, peer, other)
        val aliases = restored.aliases(id)
        val remark = AliasChange(aliases.read(other.user), "  私人备注  ")
        val version = aliases.update(remark)
        assertEquals(version, aliases.update(remark, recover = true))
        assertEquals("私人备注", aliases.read(other.user).remark)
        assertEquals("私人备注", (profiles.contacts(listOf(other.user))[other.user] as ProfileResult.Visible).name)
        assertNull(peer.aliases(other).read(id.user).remark)
        assertNull(aliases.update(AliasChange(version, "")).remark)
        val open = ContactCommand(id.user, other.user, null, 0)
        val room = sender.openDirectRoom(open)
        assertEquals(room, sender.openDirectRoom(open))
        val outbox = MessageOutbox(context, id)
        val queued = outbox.enqueue(room, "  你好 Android 👋 e\u0301  ")
        val sent = restored.withRealtime {
            assertEquals(id.user, it.info.user)
            assertEquals(id.device, it.info.device)
            assertTrue(it.info.maximumSendBytes > 0)
            assertTrue(it.heartbeat().serverTimeMs > 0)
            val sync = PersonalSync(context, id)
            val pos = sync.synchronize(it)
            assertEquals(pos, PersonalSync(context, id).position())
            assertTrue(pos.applied > 0)
            assertEquals(pos.applied, pos.acknowledged)
            val session = it
            val interrupted = IOException("snapshot ACK response lost")
            var corrupt = true
            val exchange = Exchange { body, expected, otherCase ->
                val response = if (otherCase == null) session.request(body, expected)
                    else session.request(body, expected, otherCase)
                if (body.hasSnapshotAck()) throw interrupted
                if (corrupt && response.hasSnapshotPage()) {
                    corrupt = false
                    response.toBuilder().setSnapshotPage(response.snapshotPage.toBuilder().clearPageDigest()).build()
                } else response
            }
            val bad = runCatching { sync.synchronize(exchange, requireSnapshot = true) }
            assertTrue(bad.exceptionOrNull() is com.composeim.protocol.InvalidFrame)
            assertFalse(corrupt)
            assertEquals(pos, sync.position())
            val dropped = runCatching { PersonalSync(context, id).synchronize(exchange) }
            assertSame(interrupted, dropped.exceptionOrNull())
            assertEquals(pos, sync.position())
            val rebuilt = PersonalSync(context, id).synchronize(it)
            assertTrue(rebuilt.applied >= pos.applied)
            val friend = sync.relationships().single { row -> row.target == other.user }
            assertEquals(RelationshipStatus.ACCEPTED, friend.status)
            assertEquals(rebuilt, PersonalSync(context, id).position())
            val lost = IOException("lost response")
            val failure = runCatching {
                outbox.deliver(queued) { body ->
                    val result = it.request(body, Envelope.BodyCase.MESSAGE_SEND_OPERATION_RESULT)
                    assertTrue(result.messageSendOperationResult.receipt.hasAccepted())
                    throw lost
                }
            }
            assertSame(lost, failure.exceptionOrNull())
            val reopened = MessageOutbox(context, id)
            assertEquals(listOf(queued), reopened.pending())
            val delivery = reopened.deliver(it, queued) as Delivery.Sent
            assertEquals(delivery, outbox.deliver(queued) { error("Should use stored proof") })
            assertTrue(reopened.pending().isEmpty())
            delivery
        }
        // The recipient has never selected this room. Recovery must not spend a read receipt.
        withTimeout(25_000) {
            val feed = MessagingClient(context, peer, other)
            val background = launch { feed.run() }
            try {
                feed.state.first { it.online && it.rooms.any { row -> row.entry.room == room } }
                awaitIndex(context, other, "android 👋", 1)
                assertEquals(sent.message, feed.history.messages(room).single().id)
                assertNull(feed.state.value.activeRoom)
                assertTrue(feed.state.value.messages.isEmpty())
                assertEquals(0L, PersonalSync(context, other).ownReadThrough(room))
            } finally { background.cancelAndJoin() }
        }
        peer.withRealtime {
            val directory = RoomDirectory(it)
            directory.subscribe()
            val entries = directory.list(pageSize = 1)
            val entry = entries.single { item -> item.room == room }
            assertEquals(ConversationKind.DIRECT, entry.kind)
            val before = directory.status(entries).getValue(room) as ConversationStatus.Ready
            assertEquals(1, before.unreadCount)
            assertEquals(sent.message, before.preview?.message)
            val history = RoomHistory(context, other)
            val cursor = history.synchronize(it, room, pageSize = 1)
            assertTrue(cursor >= sent.sequence)
            val reopened = RoomHistory(context, other)
            assertEquals(cursor, reopened.synchronize(it, room))
            val message = reopened.messages(room).single()
            assertEquals(sent.message, message.id)
            assertEquals(sent.sequence, message.sequence)
            assertEquals(id.user, message.sender)
            assertEquals(queued.text, message.text)
            reopened.withSearch {
                val query = com.composeim.search.SearchRequest("android 👋", group = room.toString())
                assertEquals(sent.message.toString(), search(query).hits.single().document.id)
            }
            assertEquals(sent.sequence, reopened.markRead(it, room, sent.sequence))
            assertEquals(sent.sequence, history.markRead(it, room, sent.sequence))
            val sync = PersonalSync(context, other)
            kotlinx.coroutines.withTimeout(15_000) {
                while (true) {
                    sync.synchronize(it)
                    if (sync.ownReadThrough(room) >= sent.sequence) break
                    kotlinx.coroutines.delay(500)
                }
            }
            assertEquals(sent.sequence, sync.ownReadThrough(room))
            val after = directory.status(entries).getValue(room) as ConversationStatus.Ready
            assertEquals(0, after.unreadCount)
            assertEquals(sent.sequence, after.readThrough)
        }
        withTimeout(25_000) {
            val feed = MessagingClient(context, peer, other)
            feed.open(room)
            val receiverJob = launch { feed.run() }
            feed.state.first { it.online && it.activeRoom == room && it.messages.size == 1 }
            val senderFeed = MessagingClient(context, restored, id)
            senderFeed.send(room, "离线队列恢复与实时推送", reply = sent.message)
            assertEquals("离线队列恢复与实时推送", senderFeed.state.value.pending.single().text)
            val cached = MessagingClient(context, peer, other)
            cached.restoreInbox()
            assertFalse(cached.state.value.online)
            assertEquals(sent.message, (cached.state.value.rooms.single { it.entry.room == room }.status as ConversationStatus.Ready).preview?.message)
            val senderJob = launch { senderFeed.run() }
            val updated = feed.state.first { it.messages.size == 2 }
            assertEquals("离线队列恢复与实时推送", updated.messages.first().text)
            assertEquals(sent.message, updated.messages.last().id)
            assertEquals(sent.message, updated.messages.first().reply)
            awaitIndex(context, other, "离线队列恢复与实时推送", 1)
            feed.markVisible(room, updated.messages.first().sequence)
            senderFeed.state.first { inbox ->
                inbox.rooms.any { it.entry.room == room && it.details.peerReadThrough == updated.messages.first().sequence }
            }
            feed.open(null)
            feed.state.first { it.online && it.activeRoom == null && it.messages.isEmpty() }
            senderJob.cancelAndJoin()
            receiverJob.cancelAndJoin()
        }
        // The sender's live session now recovers unselected rooms. Exercise reverse paging
        // on a fresh installation so the first message is still a real gap.
        val paging = AccountClient(CredentialVault(context, "paging$name"), AccountHttp(base, tls), gateway)
        val pagingId = paging.signIn("user_$name", password)
        paging.withRealtime {
            val local = RoomHistory(context, pagingId)
            assertTrue(local.messages(room).isEmpty())
            val recent = local.loadTail(it, room, size = 1)
            assertEquals(2L, recent.head)
            assertEquals(listOf(1L..1L), recent.gaps)
            val older = local.loadTail(it, room, before = 2, size = 1)
            assertEquals(2L, older.through)
            assertTrue(older.gaps.isEmpty())
            assertEquals(sent.message, local.messages(room).last().id)
        }
        paging.signOut()
        val favorites = peer.favorites(other)
        val favoriteId = UUID.randomUUID()
        val source = FavoriteSource(room, sent.message, 1)
        val saved = favorites.save(favoriteId, source)
        assertEquals(queued.text, saved.text)
        assertEquals(saved, favorites.save(favoriteId, source))
        assertEquals(saved, favorites.detail(favoriteId))
        assertEquals(saved, favorites.list().items.single())
        assertTrue(restored.favorites(id).list().items.isEmpty())
        val mutations = restored.mutations(id)
        val edit = Mutation(id.user, room, sent.message, 1, MessageChange.Edit("编辑后消息"))
        val edited = mutations.submit(edit) as MutationResult.Committed
        assertEquals(edited, mutations.recover(edit))
        val history = RoomHistory(context, other)
        peer.withRealtime { history.synchronize(it, room) }
        assertEquals("编辑后消息", history.messages(room).single { it.id == sent.message }.text)
        assertEquals(saved, favorites.detail(favoriteId))
        val withdraw = Mutation(id.user, room, sent.message, edited.revision, MessageChange.Withdraw)
        val withdrawn = mutations.submit(withdraw) as MutationResult.Committed
        assertEquals(withdrawn, mutations.recover(withdraw))
        peer.withRealtime { history.synchronize(it, room) }
        assertTrue(history.messages(room).single { it.id == sent.message }.withdrawn)
        history.withSearch {
            assertTrue(search(com.composeim.search.SearchRequest("编辑后消息")).hits.isEmpty())
        }
        favorites.delete(favoriteId)
        assertTrue(favorites.list().items.isEmpty())
        val groups = restored.groups(id)
        val creation = GroupCreation(id.user, "Android 测试群", listOf(other.user))
        val group = groups.create(creation)
        assertEquals(group, groups.create(creation, recover = true))
        restored.withRealtime {
            val sync = PersonalSync(context, id)
            withTimeout(12_000) {
                while (sync.conversationDetails()[group]?.name == null) {
                    sync.synchronize(it)
                    kotlinx.coroutines.delay(200)
                }
            }
            assertEquals("Android 测试群", sync.conversationDetails()[group]?.name)
            val pin = ConversationChange(group, true, false, 0, sync.conversationDetails().getValue(group).revision)
            assertTrue(pin.submit(it))
            assertTrue(pin.submit(it))
            assertFalse(pin.copy(operation = UUID.randomUUID()).submit(it))
            withTimeout(12_000) {
                while (sync.conversationDetails()[group]?.pinned != true) {
                    sync.synchronize(it)
                    kotlinx.coroutines.delay(200)
                }
            }
            val roster = groups.members(it, group, pageSize = 1)
            assertEquals(MemberRole.OWNER, roster.actorRole)
            assertEquals(MemberRole.MEMBER, roster.roles[other.user])
            assertEquals(2, roster.roles.size)
            val styles = listOf(TextSpan(0, 2, TextStyleKind.BOLD), TextSpan(2, 3, TextStyleKind.LINK, "https://example.com"))
            val rich = outbox.enqueue(group, "🙂群消息", spans = styles)
            val restoredRich = MessageOutbox(context, id).pending().single { row -> row.clientId == rich.clientId }
            assertEquals(rich, restoredRich)
            assertTrue(outbox.deliver(it, restoredRich) is Delivery.Sent)
        }
        peer.withRealtime {
            val history = RoomHistory(context, other)
            history.synchronize(it, group)
            val receivedRich = history.messages(group).single()
            assertEquals("🙂群消息", receivedRich.text)
            assertEquals(listOf(TextSpan(0, 2, TextStyleKind.BOLD),
                TextSpan(2, 3, TextStyleKind.LINK, "https://example.com")), receivedRich.spans)
        }
        verifyReaders(context, group, restored, peer, other)
        verifyForward(history, room, group, restored, id, peer)
        val upload = AttachmentUpload(room, "test.txt", "text/plain")
        val data = "安卓附件测试".repeat(470000).encodeToByteArray()
        val file = java.io.File.createTempFile("attachment", ".txt", context.cacheDir)
        try {
            file.writeBytes(data)
            val stopped = IOException("interrupt after one part")
            assertSame(stopped, runCatching {
                restored.resources(id).uploadFile(upload, file) { done, total ->
                    if (done < total) throw stopped
                }
            }.exceptionOrNull())
            val resumed = mutableListOf<Long>()
            assertEquals(upload.media, restored.resources(id).uploadFile(upload, file) { done, _ -> resumed.add(done) })
            assertEquals(listOf(data.size.toLong()), resumed)
        } finally { file.delete() }
        val attachment = outbox.enqueue(room, "", listOf(upload.media))
        val mediaSent = restored.withRealtime {
            val reopened = MessageOutbox(context, id)
            reopened.deliver(it, reopened.pending().single { row -> row.clientId == attachment.clientId }) as Delivery.Sent
        }
        peer.withRealtime { history.synchronize(it, room) }
        val received = history.messages(room).single { it.id == mediaSent.message }
        assertEquals(listOf(upload.media), received.media)
        assertEquals(data.size.toLong(), received.attachments[upload.media]?.size)
        val copy = java.io.ByteArrayOutputStream()
        val interrupted = IOException("interrupt after one block")
        val partial = runCatching {
            peer.resources(other).downloadTo(room, received.id, upload.media, { done, total ->
                if (done < total) throw interrupted
            }) { copy }
        }
        assertSame(interrupted, partial.exceptionOrNull())
        assertEquals(0, copy.size())
        peer.resources(other).downloadTo(room, received.id, upload.media) { copy }
        assertArrayEquals(data, copy.toByteArray())
        verifyActivity(context, restored, id, peer, other, room)
        val secondary = AccountClient(CredentialVault(context, "second$name"), AccountHttp(base, tls), gateway)
        val secondId = secondary.signIn("user_$name", password)
        assertEquals(id.user, secondId.user)
        secondary.withRealtime { session ->
            val fresh = RoomHistory(context, secondId)
            assertTrue(fresh.messages(room).isEmpty())
            val coverage = fresh.loadTail(session, room)
            assertTrue(coverage.gaps.isEmpty())
            val rows = fresh.messages(room)
            assertEquals(received, rows.single { it.id == mediaSent.message })
            assertTrue(rows.single { it.id == sent.message }.withdrawn)
            assertEquals(coverage.head, fresh.synchronize(session, room))
            assertEquals(rows, fresh.messages(room))
        }
        val devices = restored.devices(id)
        assertEquals(setOf(id.device, secondId.device), devices.list(1).map { it.device }.toSet())
        val revoke = devices.prepare(secondId.device)
        assertTrue(devices.revoke(revoke))
        assertTrue(devices.revoke(revoke, recover = true))
        assertTrue(devices.list().single().current)
        fun extra(label: String) = AccountClient(CredentialVault(context, "$label$name"), AccountHttp(base, tls), gateway)
        verifyBatchRevocation(id, name, password, devices, ::client, ::extra)
        verifyDirectoryRestore(restored, id, other.user, name, password, ::extra)
        verifyAdministration(group, restored, id, peer, other)
        peer.signOut()
        restored.signOut()
        val next = client()
        assertNull(next.restore())
        val renewed = next.signIn("user_$name", password)
        assertEquals(id.user, renewed.user)
        assertNotEquals(id.device, renewed.device)
        verifyPassword(next, renewed, "user_$name", password, ::client)
    }

    private suspend fun verifyDirectoryRestore(owner: AccountClient, id: Identity, friend: UUID,
        name: String, password: String, extra: (String) -> AccountClient) {
        suspend fun register(prefix: String): Pair<Contacts, UUID> {
            val client = extra(prefix)
            val user = client.signIn("${prefix}_$name", password, Registration("$prefix$name", prefix))
            return client.contacts(user) to user.user
        }
        suspend fun Contacts.apply(target: UUID, action: ContactAction) = change(prepare(state(target), action))
        val (sender, incoming) = register("sender")
        val (_, outgoing) = register("recipient")
        val (blockedPeer, blocked) = register("blocked")
        val contacts = owner.contacts(id)
        // verifyActivity disabled incoming requests on this disposable account.
        val preferences = owner.preferences(id)
        val before = preferences.read(PreferenceKind.FRIEND_REQUESTS)
        check(before.setting == PrivacySetting.FriendRequests(false))
        val denied = runCatching { sender.apply(id.user, ContactAction.REQUEST) }.exceptionOrNull()
        check(denied is ContactRejected && denied.reason == "permissionDenied")
        check(sender.pending().isEmpty() && contacts.state(incoming).relationship == "none")
        preferences.update(PreferenceChange(before, PrivacySetting.FriendRequests(true)))
        sender.apply(id.user, ContactAction.REQUEST)
        contacts.apply(outgoing, ContactAction.REQUEST)
        blockedPeer.apply(id.user, ContactAction.REQUEST)
        contacts.apply(blocked, ContactAction.BLOCK)
        val fresh = extra("directory")
        val viewer = fresh.signIn("user_$name", password)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val sync = PersonalSync(context, viewer)
        fresh.withRealtime { session ->
            sync.synchronize(session, requireSnapshot = true)
            val directory = PersonalSync(context, viewer).contacts()
            assertEquals(mapOf(friend to RelationshipStatus.ACCEPTED, incoming to RelationshipStatus.INCOMING,
                outgoing to RelationshipStatus.OUTGOING), directory.relationships.associate { it.target to it.status })
            assertEquals(setOf(blocked), directory.blocked.keys)
            contacts.apply(blocked, ContactAction.UNBLOCK)
            contacts.apply(outgoing, ContactAction.REMOVE)
            contacts.apply(incoming, ContactAction.REJECT)
            sync.synchronize(session)
            val updated = PersonalSync(context, viewer).contacts()
            assertTrue(updated.blocked.isEmpty())
            assertEquals(friend, updated.relationships.single().target)
            assertEquals(RelationshipStatus.ACCEPTED, updated.relationships.single().status)
        }
        fresh.signOut()
    }

    private suspend fun verifyBatchRevocation(id: Identity, name: String, password: String, devices: Devices,
        client: () -> AccountClient, extra: (String) -> AccountClient) {
        val tablet = extra("tablet").signIn("user_$name", password)
        val desktop = extra("desktop").signIn("user_$name", password)
        val observed = setOf(tablet.device, desktop.device)
        check(devices.prepareAll(setOf(tablet.device)) == null)
        val command = checkNotNull(devices.prepareAll(observed))
        devices.enqueue(command)
        val overlap = devices.prepare(tablet.device)
        check(runCatching { devices.enqueue(overlap) }.exceptionOrNull() is IllegalStateException)
        // Simulate restarting after confirming, but before the first submission.
        val reopened = client()
        check(reopened.restore() == id)
        val resumed = reopened.devices(id)
        val savedRevocation = checkNotNull(resumed.pending())
        check(savedRevocation.operation == command.operation && savedRevocation.targets.toSet() == observed && savedRevocation.proof == command.proof)
        check(runCatching { resumed.revoke(savedRevocation, recover = true) }.exceptionOrNull() is java.io.IOException)
        check(resumed.pending()?.operation == savedRevocation.operation)
        val later = extra("later")
        val recent = later.signIn("user_$name", password)
        check(resumed.revoke(savedRevocation))
        check(devices.pending() == null)
        // A lost response leaves the exact same command for receipt lookup.
        devices.enqueue(savedRevocation)
        check(resumed.revoke(checkNotNull(devices.pending()), recover = true))
        check(devices.pending() == null)
        check(devices.list(1).map { it.device }.toSet() == setOf(id.device, recent.device))
        later.signOut()
    }

    private suspend fun verifyPassword(next: AccountClient, renewed: Identity, handle: String, password: String, client: () -> AccountClient) {
        val replacementPassword = UUID.randomUUID().toString()
        val resetPassword = UUID.randomUUID().toString()
        val oldCode = AccountClient.recoveryCode()
        next.enableRecoveryCode(renewed, handle, password, oldCode)
        assertEquals(renewed, next.identity.value)
        next.changePassword(renewed, handle, password, replacementPassword)
        assertNull(next.identity.value)
        assertNull(client().restore())
        val invalidated = runCatching { next.recoverPassword(handle, oldCode, resetPassword) }.exceptionOrNull()
        assertTrue(invalidated is AccountFailure && invalidated.status == 401)
        val replacementPasswordId = next.signIn(handle, replacementPassword)
        val freshCode = AccountClient.recoveryCode()
        next.enableRecoveryCode(replacementPasswordId, handle, replacementPassword, freshCode)
        next.signOut()
        next.recoverPassword(handle, freshCode, resetPassword)
        assertEquals(renewed.user, next.signIn(handle, resetPassword).user)
        next.signOut()
    }
    private suspend fun verifyNicknames(room: UUID, owner: AccountClient, id: Identity, peer: AccountClient, other: Identity) {
        val api = owner.nicknames(id)
        val before = api.read(room)
        assertNull(before.name)
        assertTrue(runCatching { NicknameChange(before, "a\nb") }.isFailure)
        assertTrue(runCatching { NicknameChange(before, "昵称".repeat(14)) }.isFailure)
        val command = NicknameChange(before, "  组长e\u0301  ")
        val updated = api.update(command)
        assertEquals("组长é", updated.name)
        assertEquals(updated, api.update(command, recover = true))
        assertNull(peer.nicknames(other).read(room).name)
        val visible = peer.profiles(other).members(room, listOf(id.user))[id.user] as ProfileResult.Visible
        assertEquals(updated.name, visible.name)
        assertTrue(runCatching { api.update(NicknameChange(before, "旧页面")) }.exceptionOrNull() is ContactRejected)
        assertEquals(updated, api.read(room))
        val cleared = api.update(NicknameChange(updated, ""))
        assertNull(cleared.name)
        assertEquals(cleared, api.read(room))
    }

    private suspend fun verifyInvitations(room: UUID, owner: AccountClient, id: Identity, peer: AccountClient, other: Identity, http: AccountHttp) {
        val manager = owner.invitations(id)
        val applicant = peer.invitations(other)
        suspend fun Invitations.save(action: InviteAction, secret: InviteSecret? = null): UUID {
            val result = apply(InviteCommand(room, action), secret)
            assertTrue("Expected ${action.tag} to be applied, got $result", result is InviteResult.Saved)
            assertTrue(pending().isEmpty())
            return (result as InviteResult.Saved).id
        }
        suspend fun create(): InviteLink {
            val invite = manager.save(InviteAction.Create(manager.revision(room)))
            return manager.links(room).single { it.id == invite }
        }
        val first = create()
        assertEquals(100, first.remaining)
        val secret = InviteSecret.parse(first.secret.shareUrl())
        assertFalse(first.toString().contains(secret.raw))
        val preview = applicant.preview(secret)
        assertEquals(room, preview.room)
        assertFalse(preview.member)
        val submit = InviteCommand(room, InviteAction.Submit(preview.invite, secret, "  申请加入  "))
        assertFalse(submit.intent(other.user).toString().contains(secret.raw))
        assertTrue(runCatching { applicant.apply(submit, InviteSecret.parse("a".repeat(43))) }.exceptionOrNull() is IllegalArgumentException)
        assertTrue(applicant.pending().isEmpty())
        val lost = IOException("dropped join result")
        val dir = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
        val interrupted = Invitations(other, dir) { path, body ->
            val response = http.authorized(path, body, peer.token(other), other.device.toString().uppercase(), "POST")
            if (path.endsWith("/submit")) throw lost
            response
        }
        assertSame(lost, runCatching { interrupted.apply(submit, secret) }.exceptionOrNull())
        val mismatched = Invitations(other, dir) { path, body ->
            check(path.endsWith("/operations/recover") && !body.toString().contains(secret.raw))
            val response = http.authorized(path, body, peer.token(other), other.device.toString().uppercase(), "POST")
            response.getJSONObject("receipt").getJSONObject("_0").getJSONObject("fingerprint").put("digest", "wrong")
            response
        }
        assertTrue(runCatching { mismatched.reconcile(applicant.pending().single()) }.exceptionOrNull() is IOException)
        assertTrue(Invitations(id, dir) { _, _ -> error("network") }.pending().isEmpty())
        val saved = applicant.reconcile(applicant.pending().single()) as InviteResult.Saved
        assertEquals(saved.id, applicant.preview(secret).request)
        val request = manager.requests(room, size = 1).requests.single()
        assertEquals(other.user, request.applicant)
        assertEquals("申请加入", request.note)
        applicant.save(InviteAction.Cancel(request.id))
        assertTrue(manager.requests(room).requests.isEmpty())
        manager.save(InviteAction.Revoke(first.id, manager.revision(room)))
        assertTrue(manager.links(room).none { it.id == first.id })
        assertTrue(runCatching { applicant.preview(secret) }.isFailure)
        val second = create()
        val refused = applicant.save(InviteAction.Submit(second.id, second.secret, null), second.secret)
        manager.save(InviteAction.Decide(refused, false, manager.revision(room)))
        assertEquals(JoinStatus.REJECTED, applicant.preview(second.secret).status)
        val third = create()
        val accepted = applicant.save(InviteAction.Submit(third.id, third.secret, "你好"), third.secret)
        manager.save(InviteAction.Decide(accepted, true, manager.revision(room)))
        assertEquals(99, manager.links(room).single { it.id == third.id }.remaining)
        assertTrue(manager.requests(room).requests.isEmpty())
    }

    private suspend fun verifyAdministration(room: UUID, owner: AccountClient, id: Identity, peer: AccountClient, other: Identity) {
        val admin = owner.groupAdmin(id)
        val participant = peer.groupAdmin(other)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val history = RoomHistory(context, other)
        val message = history.messages(room).last()
        suspend fun save(command: GroupCommand, api: GroupAdmin = admin): GroupResult.Saved {
            val result = api.apply(command)
            assertTrue("Expected ${command.edit.kind} to be applied, got $result", result is GroupResult.Saved)
            assertTrue(api.pending().isEmpty())
            return result as GroupResult.Saved
        }
        suspend fun roster() = owner.withRealtime { owner.groups(id).members(it, room) }
        verifyGroupAvatar(room, owner, id, peer, other)
        val pin = admin.pinChange(room, message.id)
        assertTrue((pin.edit as GroupEdit.Pin).pinned)
        val args = InstrumentationRegistry.getArguments()
        val http = AccountHttp(URL("https://localhost:" + args.getString("accountPort")!!.toInt()), fixtureHttpTrust(args))
        val lost = IOException("lost group receipt")
        val interrupted = GroupAdmin(id, context.noBackupFilesDir) { path, body ->
            val response = http.authorized(path, body, owner.token(id), id.device.toString().uppercase(), "POST")
            if (path.endsWith("/submit")) throw lost
            response
        }
        assertSame(lost, runCatching { interrupted.apply(pin) }.exceptionOrNull())
        val recovered = admin.reconcile(admin.pending().single())
        assertTrue(recovered is GroupResult.Saved)
        assertTrue(admin.pending().isEmpty())
        peer.withRealtime { history.synchronize(it, room) }
        assertTrue(message.id in history.board(room).pinned)
        val remove = admin.pinChange(room, message.id)
        assertFalse((remove.edit as GroupEdit.Pin).pinned)
        save(remove)
        val announce = GroupCommand(room, GroupEdit.Announcement("本周群公告", 0))
        val first = save(announce)
        assertEquals(1L, first.revision)
        peer.withRealtime { history.synchronize(it, room) }
        assertEquals(GroupBoard("本周群公告", 1), history.board(room))
        assertTrue(admin.apply(GroupCommand(room, GroupEdit.Announcement("过时版本", 0))) is GroupResult.Rejected)
        val sending = MessageOutbox(context, other)
        val moderationTarget = peer.withRealtime { session ->
            sending.deliver(session, sending.enqueue(room, "管理员移除测试")) as Delivery.Sent
        }
        val redact = admin.redaction(room, moderationTarget.message, 1)
        assertSame(lost, runCatching { interrupted.apply(redact) }.exceptionOrNull())
        assertTrue(admin.reconcile(admin.pending().single()) is GroupResult.Saved)
        peer.withRealtime { history.synchronize(it, room) }
        val removed = history.messages(room).single { it.id == moderationTarget.message }
        assertTrue(removed.withdrawn)
        assertTrue(removed.text.isEmpty())
        assertEquals(2L, removed.revision)
        val policy = owner.withRealtime { it.groupPolicy(room) }
        val original = policy.permissions.getValue(MemberRole.MEMBER)
        val reduced = original - GroupPermission.SEND_MESSAGES
        assertTrue(original != reduced)
        val revision = save(GroupCommand(room, GroupEdit.Policy(MemberRole.MEMBER, reduced, policy.revision)))
        assertEquals(reduced, owner.withRealtime { it.groupPolicy(room) }.permissions[MemberRole.MEMBER])
        save(GroupCommand(room, GroupEdit.Policy(MemberRole.MEMBER, original, revision.revision)))
        assertTrue(participant.apply(GroupCommand(room, GroupEdit.Dissolve(roster().revision))) is GroupResult.Rejected)
        save(GroupCommand(room, GroupEdit.Role(other.user, MemberRole.ADMIN, roster().revision)))
        assertEquals(MemberRole.ADMIN, roster().roles[other.user])
        save(GroupCommand(room, GroupEdit.Role(other.user, MemberRole.MEMBER, roster().revision)))
        assertEquals(MemberRole.MEMBER, roster().roles[other.user])
        val sandbox = owner.groups(id).create(GroupCreation(id.user, "管理测试", listOf(other.user)))
        suspend fun members() = owner.withRealtime { owner.groups(id).members(it, sandbox) }
        val sender = MessageOutbox(context, id)
        suspend fun sendAndIndex(text: String) {
            owner.withRealtime { check(sender.deliver(it, sender.enqueue(sandbox, text)) is Delivery.Sent) }
            peer.withRealtime { history.synchronize(it, sandbox) }
            val query = com.composeim.search.SearchRequest(text, group = sandbox.toString())
            assertEquals(1, history.withSearch { search(query) }.hits.size)
        }
        suspend fun assertPurged() {
            assertTrue(history.messages(sandbox).isEmpty())
            assertEquals(0L, history.coverage(sandbox).through)
            val query = com.composeim.search.SearchRequest("撤权前消息", group = sandbox.toString())
            assertTrue(history.withSearch { search(query) }.hits.isEmpty())
            assertEquals(message.id, history.messages(room).last().id)
        }
        sendAndIndex("撤权前消息")
        val membership = members().revision
        val until = System.currentTimeMillis() + 3_600_000
        assertTrue(participant.apply(GroupCommand(sandbox, GroupEdit.Moderate(id.user, membership, until))) is GroupResult.Rejected)
        save(GroupCommand(sandbox, GroupEdit.Moderate(other.user, membership, until)))
        assertFalse(save(GroupCommand(sandbox, GroupEdit.Moderate(other.user, membership, until - 60000))).changed)
        save(GroupCommand(sandbox, GroupEdit.Moderate(other.user, membership)))
        assertFalse(other.user in members().roles)
        val local = PersonalSync(context, other)
        peer.withRealtime { session ->
            withTimeout(25000) {
                do {
                    local.synchronize(session)
                    if (local.conversationDetails()[sandbox]?.groupRevoked == true) break
                    kotlinx.coroutines.delay(250)
                } while (true)
            }
            assertPurged()
            local.synchronize(session, requireSnapshot = true)
            assertPurged()
            val denial = local.conversationDetails().getValue(sandbox)
            assertTrue(denial.groupRevoked)
            assertNull(denial.name)
            assertTrue(RoomDirectory(session).list().none { it.room == sandbox })
        }
        save(GroupCommand(sandbox, GroupEdit.Membership(other.user, members().revision, true)))
        assertTrue(other.user in members().roles)
        peer.withRealtime { session ->
            val entry = RoomDirectory(session).list().single { it.room == sandbox }
            withTimeout(25000) {
                do {
                    local.synchronize(session)
                    val details = local.conversationDetails()[sandbox]
                    if (details != null && !details.groupRevoked && details.name == "管理测试") {
                        assertEquals(entry.membership, details.viewerMembershipRevision)
                        break
                    }
                    kotlinx.coroutines.delay(250)
                } while (true)
            }
        }
        assertPurged()
        sendAndIndex("重新入群后消息")
        val leave = GroupCommand(sandbox, GroupEdit.Membership(other.user, members().revision, false))
        val interruptedLeave = GroupAdmin(other, context.noBackupFilesDir) { path, body ->
            val response = http.authorized(path, body, peer.token(other), other.device.toString().uppercase(), "POST")
            if (path.endsWith("/submit")) throw lost
            response
        }
        assertSame(lost, runCatching { interruptedLeave.apply(leave) }.exceptionOrNull())
        assertFalse(other.user in members().roles)
        assertTrue(participant.reconcile(participant.pending().single()) is GroupResult.Saved)
        assertTrue(participant.pending().isEmpty())
        verifyInvitations(sandbox, owner, id, peer, other, http)
        verifyNicknames(sandbox, owner, id, peer, other)
        assertTrue(other.user in members().roles)
        save(GroupCommand(sandbox, GroupEdit.Dissolve(members().revision)))
        val transferred = save(GroupCommand(room, GroupEdit.Transfer(other.user, roster().revision)))
        val updated = peer.withRealtime { peer.groups(other).members(it, room) }
        assertEquals(MemberRole.OWNER, updated.actorRole)
        assertEquals(transferred.revision, updated.revision)
        save(GroupCommand(room, GroupEdit.Dissolve(updated.revision)), participant)
    }

    private suspend fun verifyGroupAvatar(room: UUID, owner: AccountClient, id: Identity, peer: AccountClient, other: Identity) {
        val api = owner.groupAvatars(id)
        val viewer = peer.groupAvatars(other)
        val start = api.view(room)
        assertTrue(start.canManage)
        assertNull(start.media)
        val jpeg = java.io.ByteArrayOutputStream()
        val bitmap = android.graphics.Bitmap.createBitmap(256, 256, android.graphics.Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(android.graphics.Color.GREEN)
        assertTrue(bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, jpeg))
        bitmap.recycle()
        val media = owner.resources(id).uploadAvatar(jpeg.toByteArray(), room = room)
        val change = AvatarCommand(room, start.revision, media)
        assertTrue(api.apply(change) is AvatarResult.Saved)
        assertTrue(api.recover(change) is AvatarResult.Saved)
        val visible = viewer.view(room)
        assertEquals(media, visible.media)
        assertFalse(visible.canManage)
        val bytes = checkNotNull(peer.resources(other).groupAvatar(visible))
        assertNotNull(android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size))
        assertTrue(runCatching { owner.resources(id).groupAvatar(visible) }.isFailure)
        assertTrue(api.apply(AvatarCommand(room, start.revision, null)) is AvatarResult.Rejected)
        assertTrue(api.apply(AvatarCommand(room, visible.revision, null)) is AvatarResult.Saved)
        assertNull(viewer.view(room).media)
    }

    private suspend fun verifyAvatar(sender: AccountClient, id: Identity, peer: AccountClient, other: Identity) {
        val jpeg = java.io.ByteArrayOutputStream()
        val bitmap = android.graphics.Bitmap.createBitmap(256, 256, android.graphics.Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(android.graphics.Color.BLUE)
        assertTrue(bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 88, jpeg))
        bitmap.recycle()
        val media = sender.resources(id).uploadAvatar(jpeg.toByteArray())
        val profiles = sender.profiles(id)
        val change = ProfileChange(id.user, profiles.own().revision, avatar = AvatarChange.Set(media))
        assertTrue(profiles.update(change) is ProfileOutcome.Updated)
        assertEquals(media, profiles.own().avatar)
        val display = peer.profiles(other).contacts(listOf(id.user)).getValue(id.user) as ProfileResult.Visible
        assertEquals(media, display.profile?.avatar)
        val bytes = checkNotNull(peer.resources(other).avatar(display))
        assertNotNull(android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size))
        assertTrue(runCatching { sender.resources(id).avatar(display) }.isFailure)
        val remove = ProfileChange(id.user, profiles.own().revision, avatar = AvatarChange.Remove)
        assertTrue(profiles.update(remove) is ProfileOutcome.Updated)
        assertNull(profiles.own().avatar)
    }

    private suspend fun verifyReaders(context: android.content.Context, group: UUID, sender: AccountClient,
                                      peer: AccountClient, other: Identity) {
        val privacy = peer.preferences(other)
        suspend fun share(value: Boolean) {
            val before = privacy.read(PreferenceKind.READ_RECEIPTS)
            val old = before.setting as PrivacySetting.ReadReceipts
            if (old.group != value) privacy.update(PreferenceChange(before, old.copy(group = value)))
        }
        share(true)
        val history = RoomHistory(context, other)
        val sent = history.messages(group).single()
        peer.withRealtime { history.markRead(it, group, sent.sequence) }
        sender.withRealtime {
            assertEquals(listOf(other.user), it.readers(group, sent.id, size = 1).users)
            share(false)
            assertTrue(it.readers(group, sent.id).users.isEmpty())
        }
    }

    private suspend fun verifyForward(history: RoomHistory, room: UUID, group: UUID, restored: AccountClient, id: Identity, peer: AccountClient) {
        val api = restored.forwarding(id)
        val source = history.messages(room).single { !it.withdrawn }
        val ref = ForwardSource(room, source.id, source.revision)
        suspend fun resolve(plan: ForwardPlan, cancel: Boolean = false): ForwardProgress = withTimeout(60_000) {
            var result = api.advance(plan, submit = !cancel, cancel = cancel)
            while (!result.complete) {
                kotlinx.coroutines.delay(400)
                val reopened = restored.forwarding(id)
                val saved = reopened.pending().single()
                assertEquals(plan.operation, saved.operation)
                assertEquals(plan.sources, saved.sources)
                assertEquals(plan.targets, saved.targets)
                result = reopened.advance(saved)
            }
            assertTrue(api.pending().isEmpty())
            result
        }
        val one = api.enqueue(ForwardPlan(listOf(ref), listOf(group)))
        val accepted = resolve(one).items.single().outcome as ForwardOutcome.Sent
        peer.withRealtime {
            history.synchronize(it, group)
            val delivered = history.messages(group).single { row -> row.id == accepted.message }
            assertEquals(source.text, delivered.text)
            assertEquals(accepted.sequence, delivered.sequence)
        }
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val outbox = MessageOutbox(context, id)
        val sources = mutableListOf<ForwardSource>()
        restored.withRealtime { session ->
            repeat(21) { index ->
                val item = outbox.enqueue(room, "转发批次 $index")
                val sent = outbox.deliver(session, item) as Delivery.Sent
                sources.add(ForwardSource(room, sent.message, 1))
            }
        }
        val withdrawn = history.messages(room).single { it.withdrawn }
        sources.add(ForwardSource(room, withdrawn.id, 1))
        val targets = listOf(group, room)
        val batch = api.enqueue(ForwardPlan(sources, targets))
        assertEquals(batch.operation, api.enqueue(ForwardPlan(sources, targets)).operation)
        assertTrue(runCatching { api.enqueue(ForwardPlan(sources.take(1), listOf(room))) }.exceptionOrNull() is OverlappingForward)
        val args = InstrumentationRegistry.getArguments()
        val http = AccountHttp(URL("https://localhost:" + args.getString("accountPort")!!.toInt()), fixtureHttpTrust(args))
        var original: String? = null
        val lost = IOException("lost original terminal forward receipt")
        val interrupted = Forwarding(id, context.noBackupFilesDir) { path, body ->
            val response = http.authorized(path, body, restored.token(id), id.device.toString().uppercase(), "POST")
            if (response.has("receipt")) {
                original = response.toString()
                throw lost
            }
            response
        }
        val failure = runCatching {
            withTimeout(60000) {
                var initial = true
                while (true) {
                    interrupted.advance(batch, submit = initial)
                    initial = false
                    kotlinx.coroutines.delay(400)
                }
            }
        }
        assertSame(lost, failure.exceptionOrNull())
        val tampered = Forwarding(id, context.noBackupFilesDir) { _, _ ->
            val response = org.json.JSONObject(checkNotNull(original))
            response.getJSONObject("receipt").getJSONObject("_0").getJSONObject("receipt").getJSONObject("outcome")
                .getJSONObject("completed").getJSONObject("_0").put("resultDigest", "wrong")
            response
        }
        assertTrue(runCatching { tampered.advance(batch) }.exceptionOrNull() is com.composeim.protocol.InvalidFrame)
        val reopened = restored.forwarding(id)
        val completed = reopened.advance(reopened.pending().single())
        assertTrue(completed.complete)
        assertTrue(reopened.pending().isEmpty())
        assertEquals(42, completed.sent)
        assertEquals(2, completed.rejected)
        assertTrue(completed.items.filter { it.outcome is ForwardOutcome.Rejected }.all { it.source == withdrawn.id })
        peer.withRealtime { session ->
            for (target in targets) {
                history.synchronize(session, target)
                val received = history.messages(target, limit = 100)
                val results = completed.items.filter { it.target == target && it.outcome is ForwardOutcome.Sent }
                assertEquals(sources.take(21).map { it.message }, results.map { it.source })
                results.forEachIndexed { index, sent ->
                    val outcome = sent.outcome as ForwardOutcome.Sent
                    val message = received.single { it.id == outcome.message }
                    assertEquals(outcome.sequence, message.sequence)
                    assertEquals("转发批次 $index", message.text)
                }
            }
        }
        val cancelled = resolve(api.enqueue(ForwardPlan(sources.take(2), targets)), cancel = true)
        assertEquals(4, cancelled.cancelled)
        assertEquals(0, cancelled.sent)
    }

    private suspend fun verifyActivity(context: android.content.Context, restored: AccountClient, id: Identity, peer: AccountClient, other: Identity, room: UUID) {
        val privacy = restored.preferences(id)
        for (kind in PreferenceKind.entries) {
            val current = privacy.read(kind)
            val setting = when (val old = current.setting) {
                is PrivacySetting.StrangerMessages -> old.copy(allow = !old.allow)
                is PrivacySetting.FriendRequests -> old.copy(allow = !old.allow)
                is PrivacySetting.ReadReceipts -> old.copy(group = !old.group)
                is PrivacySetting.LiveActivity -> old.copy(typing = !old.typing)
            }
            val change = PreferenceChange(current, setting)
            val updated = privacy.update(change)
            assertEquals(updated, privacy.recover(change))
            assertEquals(updated, privacy.read(kind))
        }
        for (preferences in listOf(privacy, peer.preferences(other))) {
            val current = preferences.read(PreferenceKind.LIVE_ACTIVITY)
            val enabled = PrivacySetting.LiveActivity(true, true)
            if (current.setting != enabled) preferences.update(PreferenceChange(current, enabled))
        }
        suspend fun <T> expect(stage: String, block: suspend () -> T): T {
            val result = kotlinx.coroutines.withTimeoutOrNull(12_000) { listOf(block()) }
            return checkNotNull(result) { "Timed out at $stage" }.single()
        }
        withTimeout(60_000) {
            val caller = MessagingClient(context, restored, id)
            val callee = MessagingClient(context, peer, other)
            caller.activity.foreground(true)
            callee.activity.foreground(true)
            caller.open(room)
            callee.open(room)
            val a = launch { caller.run() }
            var b = launch { callee.run() }
            try {
                expect("caller online") { caller.state.first { it.online } }
                expect("callee online") { callee.state.first { it.online } }
                expect("caller subscribed") { caller.activity.state.first { it.room == room && it.typingSubscribed } }
                expect("callee subscribed") { callee.activity.state.first { it.room == room && it.typingSubscribed } }
                caller.activity.input(room, true)
                expect("typing visible") { callee.activity.state.first { it.typingUntil > System.currentTimeMillis() } }
                caller.activity.foreground(false)
                expect("typing ended") { callee.activity.state.first { it.typingUntil == 0L } }
                caller.activity.foreground(true)
                caller.calls.dial(room, video = false)
                val incoming = expect("incoming") { checkNotNull(callee.calls.state.first { it?.phase == CallPhase.INCOMING }) }
                assertEquals(id.user, incoming.peer)
                assertEquals(room, incoming.room)
                assertEquals(caller.calls.state.value?.id, incoming.id)
                assertNull(callee.calls.ticket.value)
                callee.calls.end(incoming.id)
                expect("ended") { caller.calls.state.first { it == null } }
                assertNull(callee.calls.state.value)

                // No callee socket exists at dial time. The new session must discover the
                // unexpired invite from CallSyncActive without an incoming push.
                b.cancelAndJoin()
                caller.calls.dial(room, video = true)
                val missed = checkNotNull(caller.calls.state.value)
                assertNull(callee.calls.state.value)
                b = launch { callee.run() }
                val recovered = expect("ringing snapshot") {
                    checkNotNull(callee.calls.state.first { it?.phase == CallPhase.INCOMING })
                }
                assertEquals(missed.id, recovered.id)
                assertEquals(room, recovered.room)
                assertEquals(id.user, recovered.peer)
                assertTrue(recovered.video)
                assertNull(callee.calls.ticket.value)
                caller.calls.end(missed.id)
                expect("recovered invitation cancelled") { callee.calls.state.first { it == null } }
            } finally {
                a.cancelAndJoin()
                b.cancelAndJoin()
            }
        }
    }

}

private fun fixtureManagers(args: android.os.Bundle): Array<javax.net.ssl.TrustManager> {
    val ca = Base64.getDecoder().decode(args.getString("loopbackCA"))
    val certificate = CertificateFactory.getInstance("X.509").generateCertificate(ca.inputStream())
    val trust = KeyStore.getInstance(KeyStore.getDefaultType()).apply {
        load(null)
        setCertificateEntry("ephemeral", certificate)
    }
    return TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(trust) }.trustManagers
}

// The production HTTP transport uses the platform provider, even on pre-29 devices.
internal fun fixtureHttpTrust(args: android.os.Bundle) = javax.net.ssl.SSLContext.getInstance("TLS").apply {
    init(null, fixtureManagers(args), null)
}.socketFactory

internal fun fixtureTrust(args: android.os.Bundle) = AccountClient.realtimeSocketFactory(fixtureManagers(args))
