package com.composeim.client

import android.graphics.Bitmap
import com.composeim.thumbhash.ThumbHash
import com.google.protobuf.ByteString
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import java.io.IOException
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

class AttachmentCopiesTest {
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private fun uuid() = UUID.randomUUID()

    private fun fixture(run: suspend (AccountClient, Identity, AccountClient, Identity, UUID, UUID) -> Unit) = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("loopbackCA"))
        val name = uuid().toString().replace("-", "").take(14)
        val base = URL("https://localhost:" + args.getString("accountPort")!!.toInt())
        val gateway = RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), fixtureTrust(args))
        fun client(prefix: String) = AccountClient(CredentialVault(context, prefix + name), AccountHttp(base, fixtureHttpTrust(args)), gateway)
        val first = client("a")
        val second = client("b")
        val owner = first.signIn("user_$name", uuid().toString(), Registration("id$name", "甲"))
        val peer = second.signIn("peer_$name", uuid().toString(), Registration("to$name", "乙"))
        try {
            val a = first.contacts(owner)
            val b = second.contacts(peer)
            a.change(a.prepare(a.state(peer.user), ContactAction.REQUEST))
            b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
            val room = a.openDirectRoom(ContactCommand(owner.user, peer.user, null, 0))
            val group = first.groups(owner).create(GroupCreation(owner.user, "复制附件", listOf(peer.user)))
            run(first, owner, second, peer, room, group)
        } finally {
            second.signOut()
            first.signOut()
        }
    }

    @Test fun browseRemoteFilesBeforeReadingHistory() = fixture { first, owner, second, peer, room, _ ->
        val sender = MessageOutbox(context, owner)
        val sent = (1..2).map { n ->
            val media = first.resources(owner).upload(AttachmentUpload(room, "远端-$n.txt", "text/plain"),
                "正文$n".encodeToByteArray())
            val pending = sender.enqueue(room, "", listOf(media))
            val id = first.withRealtime { (sender.deliver(it, pending) as Delivery.Sent).message }
            id to media
        }
        val history = RoomHistory(context, peer)
        second.withRealtime { session ->
            val directory = RoomDirectory(session)
            val entry = directory.list().single { it.room == room }
            val status = directory.status(listOf(entry)).getValue(room)
            check(status is ConversationStatus.Ready)
            history.saveDirectory(listOf(Conversation(entry, status, ConversationDetails())))
        }
        val resources = second.resources(peer)
        val query = RoomFileQuery(room, FileCategory.FILE, limit = 1)
        assertEquals(RoomFileProgress.MORE, history.syncFiles(resources, query))
        val file = history.files().entries.single()
        assertEquals(sent.last(), file.message to file.media)
        assertEquals("远端-2.txt", file.info.name)
        assertEquals(RoomFileProgress.COMPLETE, RoomHistory(context, peer).syncFiles(resources, query))
        assertEquals(sent.reversed(), history.files().entries.map { it.message to it.media })
        assertTrue(history.messages(room).isEmpty())
        assertEquals(0L, history.coverage(room).through)
        history.retain(file, resources)
        assertEquals(file.message, history.files(FileQuery(retainedOnly = true)).entries.single().message)
        val copy = java.io.ByteArrayOutputStream()
        resources.downloadTo(room, file.message, file.media) { copy }
        assertArrayEquals("正文2".encodeToByteArray(), copy.toByteArray())
        second.withRealtime { history.synchronize(it, room) }
        assertEquals(sent.reversed(), history.files().entries.map { it.message to it.media })
        val row = history.messages(room).single { it.id == file.message }
        check(first.mutations(owner).submit(Mutation(owner.user, room, row.id, row.revision,
            MessageChange.Withdraw)) is MutationResult.Committed)
        second.withRealtime { history.synchronize(it, room) }
        assertEquals(sent.first().first, history.files().entries.single().message)
        assertEquals(0L, history.retainedBytes())
    }

    @Test fun deniedGroupDirectoryDropsRetainedOriginalBeforeMembershipSync() = fixture { first, owner, second, peer, _, group ->
        val media = first.resources(owner).upload(AttachmentUpload(group, "群文件.txt", "text/plain"),
            "群文件".encodeToByteArray())
        val sender = MessageOutbox(context, owner)
        val pending = sender.enqueue(group, "", listOf(media))
        first.withRealtime { check(sender.deliver(it, pending) is Delivery.Sent) }
        val history = RoomHistory(context, peer)
        second.withRealtime { session ->
            val directory = RoomDirectory(session)
            val entry = directory.list().single { it.room == group }
            val status = directory.status(listOf(entry)).getValue(group)
            check(status is ConversationStatus.Ready)
            history.saveDirectory(listOf(Conversation(entry, status, ConversationDetails())))
        }
        val resources = second.resources(peer)
        val query = RoomFileQuery(group)
        assertEquals(RoomFileProgress.COMPLETE, history.syncFiles(resources, query))
        val file = history.files().entries.single()
        history.retain(file, resources)
        assertTrue(history.retainedBytes() > 0)
        val members = first.withRealtime { first.groups(owner).members(it, group) }
        val leave = GroupCommand(group, GroupEdit.Membership(peer.user, members.revision, false))
        check(second.groupAdmin(peer).apply(leave) is GroupResult.Saved)
        assertEquals(RoomFileProgress.DENIED, history.syncFiles(resources, query, restart = true))
        val reopened = RoomHistory(context, peer)
        assertTrue(reopened.files().entries.isEmpty())
        assertEquals(0L, reopened.retainedBytes())
    }

    @Test fun importAuthorizedVariantsAndStickers() = fixture { first, owner, second, peer, room, group ->
        fun jpeg(size: Int): ByteArray {
            val image = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            image.eraseColor(android.graphics.Color.BLUE)
            return java.io.ByteArrayOutputStream().apply {
                check(image.compress(Bitmap.CompressFormat.JPEG, 89, this))
                image.recycle()
            }.toByteArray()
        }
        val bytes = jpeg(640)
        val preview = jpeg(320)
        val hash = ThumbHash.encode(1, 1, byteArrayOf(0, 0, -1, -1))
        val previews = AttachmentPreviews(640, 640, ByteString.copyFrom(preview),
            ByteString.copyFrom(bytes), ByteString.copyFrom(hash.toByteArray()))
        val original = first.resources(owner).upload(AttachmentUpload(room, "photo.jpg", "image/jpeg",
            previews = previews), bytes)
        val sender = MessageOutbox(context, owner)
        val sent = sender.enqueue(room, "", listOf(original))
        val message = first.withRealtime { (sender.deliver(it, sent) as Delivery.Sent).message }
        val avatars = first.profiles(owner)
        val avatar = first.resources(owner).uploadAvatar(jpeg(256))
        check(avatars.update(ProfileChange(owner.user, avatars.own().revision,
            avatar = AvatarChange.Set(avatar))) is ProfileOutcome.Updated)
        val contact = second.profiles(peer).contacts(listOf(owner.user)).getValue(owner.user) as ProfileResult.Visible
        val avatarSource = checkNotNull(contact.avatarImportSource)
        val resources = second.resources(peer)
        val avatarBytes = checkNotNull(resources.avatar(contact))
        val derived = resources.previewImportSource(room, message, original)
        assertNotNull(derived.variant)
        assertArrayEquals(preview, resources.preview(room, message, original))
        val stickers = second.stickers(peer)
        val sticker = stickers.save(room, message, original)
        val saved = checkNotNull(sticker.importSource)
        assertEquals(saved, stickers.list().single().importSource)
        val imports = second.resourceImports(peer)
        suspend fun refused(api: ResourceImports, source: ImportSource) {
            val error = runCatching { api.create(ResourceImport(source, group)) }.exceptionOrNull()
            assertTrue("Unauthorized source: $error", error is AccountFailure && error.status == 404)
        }
        refused(first.resourceImports(owner), saved)
        val jobs = listOf(derived, avatarSource, saved).map { ResourceImport(it, group) }
        for (job in jobs) {
            val initial = imports.create(job)
            assertTrue(initial.state !in setOf(ImportState.FAILED, ImportState.CANCELLED))
            withTimeout(30000) {
                while (true) {
                    val current = second.resourceImports(peer).status(job)
                    if (current.bindable) break
                    check(current.state in setOf(ImportState.PENDING, ImportState.COPYING, ImportState.PROCESSING))
                    delay(250)
                }
            }
        }
        val queue = MessageOutbox(context, peer)
        val attachment = queue.enqueue(group, "", jobs.map { it.media })
        val copy = second.withRealtime { (queue.deliver(it, attachment) as Delivery.Sent).message }
        for ((job, expected) in jobs.zip(listOf(preview, avatarBytes, bytes))) {
            assertArrayEquals(expected, first.resources(owner).download(group, copy, job.media))
        }
        stickers.delete(sticker.id)
        refused(imports, saved)
        check(avatars.update(ProfileChange(owner.user, avatars.own().revision,
            avatar = AvatarChange.Remove)) is ProfileOutcome.Updated)
        refused(imports, avatarSource)
    }

    @Test fun copyMessageToGroupAfterLostCreateResponse() = fixture { first, owner, second, peer, room, group ->
        val originals = listOf("附件甲".repeat(180).encodeToByteArray(), ByteArray(12345) { (it % 191).toByte() })
        val media = originals.mapIndexed { n, bytes ->
            first.resources(owner).upload(AttachmentUpload(room, "doc$n.bin", "application/octet-stream"), bytes)
        }
        val sender = MessageOutbox(context, owner)
        val source = sender.enqueue(room, "此文字不应被复制", media)
        val receipt = first.withRealtime { sender.deliver(it, source) as Delivery.Sent }
        val history = RoomHistory(context, peer)
        second.withRealtime { history.synchronize(it, room) }
        val received = history.messages(room).single { it.id == receipt.message }
        assertEquals(media, received.media)

        val outbox = MessageOutbox(context, peer)
        val lost = IOException("lost import response")
        val interrupted = AttachmentCopies(outbox, {}, {}, { path, body ->
            second.importResource(peer, path, body)
            throw lost
        }, {})
        val job = interrupted.enqueue(room, received, group)
        assertTrue(runCatching { interrupted.enqueue(room, received, group) }.exceptionOrNull() is OverlappingCopy)
        assertSame(lost, runCatching { interrupted.advance(job.id) }.exceptionOrNull())
        assertTrue(outbox.pending().isEmpty())
        assertTrue(MessagingClient(context, first, owner).attachmentCopies.pending().isEmpty())
        val copies = MessagingClient(context, second, peer).attachmentCopies
        assertEquals(listOf(job), copies.pending())
        withTimeout(90000) {
            while (copies.advance(job.id) == CopyResult.WAITING) delay(250)
        }
        assertEquals(CopyResult.QUEUED, copies.advance(job.id))
        assertTrue(copies.pending().isEmpty())
        val queued = outbox.pending().single()
        assertEquals(job.id, queued.clientId)
        assertEquals(group, queued.room)
        assertEquals("", queued.text)
        assertEquals(2, queued.media.distinct().size)
        assertTrue(queued.media.none { it in media })
        val delivered = second.withRealtime { outbox.deliver(it, queued) as Delivery.Sent }
        val target = RoomHistory(context, owner)
        first.withRealtime { target.synchronize(it, group) }
        val copy = target.messages(group).single { it.id == delivered.message }
        assertNull(copy.forwardedFrom)
        assertTrue(copy.text.isEmpty() && copy.mentions.isEmpty() && copy.reply == null)
        assertEquals(queued.media, copy.media)
        for ((index, id) in copy.media.withIndex()) {
            assertArrayEquals(originals[index], first.resources(owner).download(group, copy.id, id))
        }
        assertEquals(CopyResult.QUEUED, copies.cancel(job.id))
        assertTrue(outbox.pending().isEmpty())
        assertEquals(delivered, outbox.deliver(queued) { error("must not submit twice") })

        // Lose another create receipt, then cancel without ever binding the new media.
        val abandoned = interrupted.enqueue(room, received, group)
        assertSame(lost, runCatching { interrupted.advance(abandoned.id) }.exceptionOrNull())
        assertEquals(CopyResult.CANCELLED, copies.cancel(abandoned.id))
        assertTrue(outbox.pending().isEmpty() && copies.pending().isEmpty())

        val withdraw = Mutation(owner.user, room, received.id, received.revision, MessageChange.Withdraw)
        assertTrue(first.mutations(owner).submit(withdraw) is MutationResult.Committed)
        // A stale local row cannot authorize a fresh copy after withdrawal.
        val refused = copies.enqueue(room, received, group)
        val rejection = runCatching { copies.advance(refused.id) }.exceptionOrNull()
        assertTrue("Unexpected refusal $rejection", rejection is AccountFailure && rejection.status == 404)
        assertTrue(outbox.pending().isEmpty())
        assertEquals(CopyResult.CANCELLED, copies.cancel(refused.id))
        first.withRealtime { target.synchronize(it, group) }
        assertEquals(listOf(copy), target.messages(group).filter { it.media.isNotEmpty() })
    }

    private fun source() = RoomMessage(uuid(), uuid(), 1, 1, 1, "原文", false, listOf(uuid()))

    private fun JSONObject.response(state: String): JSONObject {
        val home = JSONObject().put("room", getJSONObject("targetUsage").getJSONObject("messageAttachment"))
        return JSONObject().put("mediaID", getJSONObject("targetMediaID")).put("state", state)
            .put("locator", JSONObject().put("home", home).put("operationID", getJSONObject("operationID")))
            .apply { if (state == "ready") put("bindableUntilUnixMilliseconds", System.currentTimeMillis() + 300000) }
    }

    @Test fun migrateInterruptedMessageAndResumeStickerWithoutRecreatingEither() = runBlocking<Unit> {
        val identity = Identity(uuid(), uuid())
        val outbox = MessageOutbox(context, identity)
        val legacy = AttachmentCopy(uuid(), uuid(), uuid(), uuid(), 1, true)
        val operation = uuid()
        val media = uuid()
        val file = java.io.File(context.noBackupFilesDir, "text-${identity.user}-${identity.device}.sqlite")
        android.database.sqlite.SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("""CREATE TABLE attachment_copies(batch TEXT, ordinal INTEGER, source_room TEXT, message TEXT,
                source TEXT, target TEXT, operation TEXT, media TEXT, state TEXT, cancelling INTEGER)""")
            db.execSQL("INSERT INTO attachment_copies VALUES(?,0,?,?,?,?,?,?,'unknown',1)",
                arrayOf(legacy.id, legacy.sourceRoom, legacy.message, uuid(), legacy.target, operation, media).map { it.toString() }.toTypedArray())
        }
        val source = ImportSource.Sticker(uuid(), uuid())
        lateinit var declaration: JSONObject
        val interrupted = AttachmentCopies(outbox, {}, {}, { path, body ->
            assertEquals("/api/resource-imports", path)
            val data = body.getJSONObject("source").getJSONObject("sticker")
            assertEquals(source.sticker, UUID.fromString(data.getString("stickerID")))
            assertEquals(source.media, UUID.fromString(data.getJSONObject("mediaID").getString("rawValue")))
            declaration = body
            throw IOException("interrupted")
        }, {})
        val task = interrupted.enqueue(source, legacy.target)
        assertEquals(listOf(legacy, task), interrupted.pending())
        assertTrue(runCatching { interrupted.advance(task.id) }.exceptionOrNull() is IOException)
        val restored = AttachmentCopies(MessageOutbox(context, identity), {}, {}, { path, body ->
            when (path) {
                "/api/resource-imports/cancel" -> {
                    assertEquals(operation, UUID.fromString(body.getJSONObject("operationID").getString("rawValue")))
                    JSONObject().put("locator", body).put("state", "cancelled")
                        .put("mediaID", JSONObject().put("rawValue", media.toString()))
                }
                "/api/resource-imports/status" -> {
                    assertEquals(declaration.getJSONObject("operationID").toString(), body.getJSONObject("operationID").toString())
                    declaration.response("ready")
                }
                else -> error("replayed create")
            }
        }, {})
        assertEquals(CopyResult.CANCELLED, restored.advance(legacy.id))
        assertEquals(CopyResult.QUEUED, restored.advance(task.id))
        assertEquals(CopyResult.QUEUED, restored.advance(task.id))
        assertEquals(task.id, outbox.pending().single().clientId)
        assertTrue(restored.pending().isEmpty())
    }

    @Test fun pauseSurvivesRestartAndCannotClearServerDelayOrCancel() = runBlocking<Unit> {
        val identity = Identity(uuid(), uuid())
        var calls = 0
        fun api() = AttachmentCopies(MessageOutbox(context, identity), {}, {}, { _, _ ->
            calls++
            throw AccountFailure(429, 600, null)
        }, { error("unexpected send") })
        val task = api().enqueue(uuid(), source(), uuid())
        assertTrue(runCatching { api().advance(task.id) }.exceptionOrNull() is AccountFailure)
        val paused = checkNotNull(api().pause(task.id))
        assertTrue(paused.paused && paused.retryAtMillis > System.currentTimeMillis())
        assertEquals(paused, api().pending().single())
        assertEquals(CopyResult.PAUSED, api().advance(task.id))
        assertEquals(paused.copy(paused = false), api().resume(task.id))
        assertEquals(CopyResult.WAITING, api().advance(task.id))
        assertEquals(1, calls)
        assertNotNull(api().pause(task.id))
        assertEquals(CopyResult.WAITING, api().cancel(task.id))
        assertNull(api().resume(task.id))
        assertNull(api().pause(task.id))
        val cancelling = api().pending().single()
        assertTrue(cancelling.cancelling && !cancelling.paused)
        val unstarted = api().enqueue(uuid(), source(), uuid())
        api().pause(unstarted.id)
        assertEquals(CopyResult.CANCELLED, api().cancel(unstarted.id))
        assertEquals(1, calls)
    }

    @Test fun pauseWaitsForInflightReceiptAndResumeUsesSameOperation() = runBlocking<Unit> {
        for (state in listOf("copying", "ready", "failed")) {
            val outbox = MessageOutbox(context, Identity(uuid(), uuid()))
            val entered = CompletableDeferred<Unit>()
            val release = CompletableDeferred<Unit>()
            lateinit var original: JSONObject
            val api = AttachmentCopies(outbox, {}, {}, { path, body ->
                if (path == "/api/resource-imports") {
                    original = body
                    entered.complete(Unit)
                    release.await()
                    body.response(state)
                } else {
                    assertEquals("/api/resource-imports/status", path)
                    assertEquals(original.getJSONObject("operationID").toString(), body.getJSONObject("operationID").toString())
                    original.response("ready")
                }
            }, {})
            val task = api.enqueue(ImportSource.Sticker(uuid(), uuid()), uuid())
            val send = async { api.advance(task.id) }
            withTimeout(5000) { entered.await() }
            val pausing = async { api.pause(task.id) }
            withTimeout(5000) { while (!api.pending().single().paused) yield() }
            assertFalse(pausing.isCompleted)
            release.complete(Unit)
            when (state) {
                "ready" -> assertEquals(CopyResult.QUEUED, send.await())
                "failed" -> assertEquals(CopyResult.FAILED, send.await())
                else -> {
                    assertEquals(CopyResult.WAITING, send.await())
                    assertTrue(checkNotNull(pausing.await()).paused)
                    assertEquals(CopyResult.PAUSED, api.advance(task.id))
                    assertEquals(task, api.resume(task.id))
                    assertEquals(CopyResult.QUEUED, api.advance(task.id))
                }
            }
            if (state != "copying") assertNull(pausing.await())
            assertNull(api.resume(task.id))
            assertEquals(if (state == "failed") 0 else 1, outbox.pending().size)
        }
    }

    @Test fun rejectUnrelatedAndExpiredResponses() = runBlocking {
        val outbox = MessageOutbox(context, Identity(uuid(), uuid()))
        val target = uuid()
        val invalid = listOf<(JSONObject) -> Unit>(
            { it.getJSONObject("locator").getJSONObject("operationID").put("rawValue", uuid().toString()) },
            { it.getJSONObject("locator").getJSONObject("home").getJSONObject("room").getJSONObject("_0").put("rawValue", uuid().toString()) },
            { it.getJSONObject("mediaID").put("rawValue", uuid().toString()) },
            { it.remove("bindableUntilUnixMilliseconds") },
            { it.put("state", "processing") },
            { it.put("state", "not-a-state") },
        )
        for (mutate in invalid) {
            val api = AttachmentCopies(outbox, {}, {}, { path, body ->
                if (path.endsWith("/cancel")) throw AccountFailure(404, null, null)
                body.response("ready").also(mutate)
            }, { error("invalid response was published") })
            val job = api.enqueue(uuid(), source(), target)
            assertTrue(runCatching { api.advance(job.id) }.exceptionOrNull() is com.composeim.protocol.InvalidFrame)
            assertEquals(CopyResult.CANCELLED, api.cancel(job.id))
        }
        val expired = AttachmentCopies(outbox, {}, {}, { _, body ->
            body.response("ready").put("bindableUntilUnixMilliseconds", 1)
        }, { error("expired response was published") })
        val job = expired.enqueue(uuid(), source(), target)
        assertEquals(CopyResult.FAILED, expired.advance(job.id))
        assertEquals(CopyResult.CANCELLED, expired.cancel(job.id))
        assertTrue(expired.pending().isEmpty() && outbox.pending().isEmpty())
    }

    @Test fun cancellationFencesInflightHandoffAndSurvivesInterruption() = runBlocking {
        val outbox = MessageOutbox(context, Identity(uuid(), uuid()))
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        lateinit var declaration: JSONObject
        val api = AttachmentCopies(outbox, {}, {}, { path, body ->
            check(path == "/api/resource-imports")
            declaration = body
            entered.complete(Unit)
            release.await()
            body.response("ready")
        }, { error("cancelled send was published") })
        val job = api.enqueue(uuid(), source(), uuid())
        val send = async { api.advance(job.id) }
        withTimeout(5000) { entered.await() }
        val cancel = async { api.cancel(job.id) }
        withTimeout(5000) { while (!api.pending().single().cancelling) yield() }
        cancel.cancelAndJoin()
        release.complete(Unit)
        assertEquals(CopyResult.WAITING, send.await())
        val restored = AttachmentCopies(outbox, {}, {}, { path, body ->
            assertEquals("/api/resource-imports/cancel", path)
            assertEquals(declaration.getJSONObject("operationID").toString(), body.getJSONObject("operationID").toString())
            declaration.response("cancelled")
        }, { error("unexpected send") })
        assertTrue(restored.pending().single().cancelling)
        assertEquals(CopyResult.CANCELLED, restored.advance(job.id))
        assertTrue(outbox.pending().isEmpty() && restored.pending().isEmpty())
        val unsent = api.enqueue(uuid(), source(), uuid())
        assertEquals(CopyResult.CANCELLED, api.cancel(unsent.id))
    }

    @Test fun cancelDuringMissingStatusStillReconcilesUnknownOperation() = runBlocking {
        val outbox = MessageOutbox(context, Identity(uuid(), uuid()))
        val checking = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val paths = mutableListOf<String>()
        val api = AttachmentCopies(outbox, {}, {}, { path, _ ->
            paths.add(path.substringAfter("/api/resource-imports"))
            when (paths.size) {
                1 -> throw IOException("create response lost")
                2 -> {
                    checking.complete(Unit)
                    release.await()
                    throw AccountFailure(404, null, null)
                }
                3 -> throw AccountFailure(404, null, null)
                else -> error("unexpected replay")
            }
        }, { error("cancelled send was published") })
        val job = api.enqueue(uuid(), source(), uuid())
        assertTrue(runCatching { api.advance(job.id) }.exceptionOrNull() is IOException)
        val retry = async { api.advance(job.id) }
        withTimeout(5000) { checking.await() }
        val cancel = async { api.cancel(job.id) }
        withTimeout(5000) { while (!api.pending().single().cancelling) yield() }
        release.complete(Unit)
        assertEquals(CopyResult.WAITING, retry.await())
        assertEquals(CopyResult.CANCELLED, cancel.await())
        assertEquals(listOf("", "/status", "/cancel"), paths)
        assertTrue(api.pending().isEmpty() && outbox.pending().isEmpty())
    }

    @Test fun reconcileBeforeReplayAndNeverRecreateConfirmedImport() = runBlocking {
        val outbox = MessageOutbox(context, Identity(uuid(), uuid()))
        val requests = mutableListOf<String>()
        lateinit var declaration: JSONObject
        val api = AttachmentCopies(outbox, {}, {}, { path, body ->
            requests.add(path.substringAfter("/api/resource-imports"))
            when (requests.size) {
                1 -> { declaration = body; throw IOException("request lost") }
                2, 4 -> throw AccountFailure(404, null, null)
                3 -> {
                    assertEquals(declaration.toString(), body.toString())
                    body.response("copying")
                }
                5 -> declaration.response("ready")
                else -> error("unexpected request")
            }
        }, {})
        val job = api.enqueue(uuid(), source(), uuid())
        assertTrue(runCatching { api.advance(job.id) }.exceptionOrNull() is IOException)
        assertEquals(CopyResult.WAITING, api.advance(job.id))
        assertTrue(runCatching { api.advance(job.id) }.exceptionOrNull() is AccountFailure)
        assertTrue(outbox.pending().isEmpty())
        val results = List(2) { async { api.advance(job.id) } }.awaitAll()
        assertEquals(listOf(CopyResult.QUEUED, CopyResult.QUEUED), results)
        assertEquals(listOf("", "/status", "", "/status", "/status"), requests)
        assertEquals(job.id, outbox.pending().single().clientId)
    }
}
