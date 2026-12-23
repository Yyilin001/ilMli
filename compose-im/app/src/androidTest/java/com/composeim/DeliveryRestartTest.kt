package com.composeim

import android.app.Application
import android.content.Intent
import android.content.ContentValues
import android.provider.MediaStore
import android.os.Build
import java.security.MessageDigest
import android.provider.DocumentsContract
import android.view.accessibility.AccessibilityNodeInfo
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.test.core.app.ActivityScenario
import android.app.job.JobScheduler
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.io.File
import java.io.IOException
import java.net.URL
import java.security.KeyStore
import java.security.cert.CertificateFactory
import java.util.UUID
import javax.net.ssl.TrustManagerFactory
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.json.JSONObject
import org.junit.Assume.assumeTrue
import org.junit.Test

class DeliveryRestartTest {
    private fun digest(bytes: ByteArray) =
        java.util.Base64.getEncoder().encodeToString(MessageDigest.getInstance("SHA-256").digest(bytes))

    private suspend fun createDocument(name: String, retain: suspend (android.net.Uri) -> Unit): android.net.Uri {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val result = CompletableDeferred<android.net.Uri>()
        ActivityScenario.launch(ComponentActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                val contract = ActivityResultContracts.StartActivityForResult()
                val launcher = activity.activityResultRegistry.register("job-document", contract) { response ->
                    result.complete(checkNotNull(response.data?.data))
                }
                launcher.launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TITLE, name)
                    putExtra(DocumentsContract.EXTRA_INITIAL_URI,
                        DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", "primary:Download"))
                })
            }
            return withTimeout(20000) {
                while (!result.isCompleted) {
                    delay(300)
                    val root = automation.rootInActiveWindow ?: continue
                    if (!root.packageName.toString().endsWith(".documentsui")) continue
                    if (root.findAccessibilityNodeInfosByText(name).isEmpty()) continue
                    val button = root.findAccessibilityNodeInfosByViewId("android:id/button1").singleOrNull() ?: continue
                    if (button.isEnabled && button.performAction(AccessibilityNodeInfo.ACTION_CLICK)) break
                }
                result.await().also { retain(it) }
            }
        }
    }

    private fun richDraft(reply: UUID) = MessageDraft(
        androidx.compose.ui.text.input.TextFieldValue("群聊🙂未发送", androidx.compose.ui.text.TextRange(2, 0)),
        handles = "@all", reply = reply).format(TextStyleKind.BOLD)

    @Test fun queuedBeforeProcessExit() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("deliveryPhase"))
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        check(BuildConfig.ACCOUNT_BASE == "https://localhost:" + args.getString("accountPort"))
        check(BuildConfig.GATEWAY_HOST == "localhost" && BuildConfig.GATEWAY_PORT.toString() == args.getString("gatewayPort"))
        val app = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as Application
        val sender = checkNotNull(configuredClient(app))
        val ca = java.util.Base64.getDecoder().decode(BuildConfig.LOCAL_JOB_CA)
        val store = KeyStore.getInstance(KeyStore.getDefaultType()).apply {
            load(null)
            setCertificateEntry("local", CertificateFactory.getInstance("X.509").generateCertificate(ca.inputStream()))
        }
        val managers = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(store) }
        val trust = AccountClient.realtimeSocketFactory(managers.trustManagers)
        val peer = AccountClient.create(app, URL(BuildConfig.ACCOUNT_BASE + "/"), "localhost", BuildConfig.GATEWAY_PORT, trust)
        val settings = app.getSharedPreferences("job-test", 0)
        val data = "安卓附件测试".repeat(470000).encodeToByteArray()
        // The second upload must not reuse the already stored object by content hash.
        fun restartData() = "安卓续传测试".repeat(470000).encodeToByteArray()
        when (args.getString("deliveryPhase")) {
            "queue" -> {
                val name = UUID.randomUUID().toString().replace("-", "").take(12)
                val id = sender.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "发送端"))
                val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接收端"))
                val first = sender.contacts(id)
                val second = peer.contacts(other)
                first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
                second.change(second.prepare(second.state(id.user), ContactAction.ACCEPT))
                val room = first.openDirectRoom(ContactCommand(id.user, other.user, null, 0))
                val draft = AttachmentDraft(app, id, room)
                val command = AttachmentUpload(room, "job.txt", "text/plain")
                val directory = checkNotNull(draft.input.parentFile)
                directory.mkdirs()
                draft.input.writeBytes(data)
                File(directory, "$room.json").writeText(JSONObject().put("name", command.name)
                    .put("type", command.contentType).put("media", command.media.toString())
                    .put("operation", command.operation.toString()).toString())
                draft.resume(command)
                draft.pause()
                check(AttachmentDraft.resumable(app, id).isEmpty())
                // The previous process died before publishing a manifest for another import.
                val orphan = UUID.randomUUID()
                for (suffix in listOf("data", "tmp", "resume", "resume.tmp")) {
                    File(directory, "$orphan.$suffix").writeText("partial")
                }
                check(settings.edit().putString("orphan", orphan.toString()).commit())
                // A paused draft has a manifest but deliberately lacks a resume marker.
                val paused = UUID.randomUUID()
                File(directory, "$paused.data").writeText("paused")
                File(directory, "$room.json").copyTo(File(directory, "$paused.json"))
                check(settings.edit().putString("paused", paused.toString()).commit())
                draft.resume(command)
                val stop = IOException("stop after one part")
                val result = runCatching {
                    sender.resources(id).uploadFile(command, draft.input) { done, total -> if (done < total) throw stop }
                }
                check(result.exceptionOrNull() === stop)
                val group = sender.groups(id).create(GroupCreation(id.user, "后台转发来源", listOf(other.user)))
                val outbox = MessageOutbox(app, id)
                val forwards = sender.forwarding(id)
                sender.withRealtime { session ->
                    for (text in listOf("后台转发", "应取消")) {
                        val sent = outbox.deliver(session, outbox.enqueue(group, text)) as Delivery.Sent
                        if (text == "后台转发") check(settings.edit().putString("group", group.toString())
                            .putString("reply", sent.message.toString()).commit())
                        val plan = forwards.enqueue(ForwardPlan(listOf(ForwardSource(group, sent.message, 1)), listOf(room)))
                        if (text == "应取消") check(forwards.requestCancellation(plan))
                    }
                }
                val feed = MessagingClient(app, sender, id)
                feed.send(room, "后台消息")
                check(!DeliveryJobs.deliver(app, DeliveryJobs.scope(other)))
                check(MessageOutbox(app, id).pending().size == 1)
                check(AttachmentDraft.resumable(app, id) == listOf(room))
                check(settings.edit().putString("room", room.toString()).putString("media", command.media.toString()).commit())
                check(DeliveryJobs.schedule(app, id))
                check(DeliveryJobs.schedule(app, id))
                val pending = app.getSystemService(JobScheduler::class.java).getPendingJob(DeliveryJobs.ID)
                check(pending != null && pending.isPersisted && pending.extras.keySet() == setOf("scope"))
            }
            "verify" -> {
                val id = checkNotNull(sender.restore())
                val other = checkNotNull(peer.restore())
                val room = UUID.fromString(settings.getString("room", null))
                val media = UUID.fromString(settings.getString("media", null))
                check(MessageOutbox(app, id).pending().isEmpty())
                check(MessageOutbox(app, id).failed().isEmpty())
                check(AttachmentDraft(app, id, room).pending() == null)
                check(AttachmentDraft.resumable(app, id).isEmpty())
                val paused = AttachmentDraft(app, id, UUID.fromString(settings.getString("paused", null)))
                check(paused.pending() != null && paused.scheduled() == null && paused.input.readText() == "paused")
                val orphan = checkNotNull(settings.getString("orphan", null))
                check(checkNotNull(paused.input.parentFile?.list()).none { it.startsWith("$orphan.") })
                paused.clear()
                val history = RoomHistory(app, other)
                peer.withRealtime { history.synchronize(it, room) }
                val rows = history.messages(room)
                check(rows.size == 3 && rows.all { it.sender == id.user })
                check(rows.count { it.text == "后台转发" } == 1 && rows.none { it.text == "应取消" })
                check(sender.forwarding(id).pending().isEmpty())
                val attachment = rows.single { it.media == listOf(media) }
                check(rows.single { it.text == "后台消息" }.sequence < attachment.sequence)
                val copy = java.io.ByteArrayOutputStream()
                peer.resources(other).downloadTo(room, attachment.id, media) { copy }
                check(data.contentEquals(copy.toByteArray()))
                val queue = DownloadQueue(app, id)
                val document = createDocument(checkNotNull(args.getString("document"))) {
                    check(queue.retain(DocumentSave(room, attachment.id, media, it)))
                }
                val save = DocumentSave(room, attachment.id, media, document)
                val pause = IOException("interrupt download after one verified block")
                val partial = runCatching {
                    queue.copy(sender, save, true) { done, total -> if (done < total) throw pause }
                }
                check(partial.exceptionOrNull() === pause)
                check(queue.pending().single() == save)
                if (Build.VERSION.SDK_INT >= 29) {
                    val resolver = app.contentResolver
                    val uri = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, "delivery-$room.mp4")
                        put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }))
                    val draft = AttachmentDraft(app, id, room)
                    try {
                        InstrumentationRegistry.getInstrumentation().context.assets.open("seek.mp4").use { source ->
                            checkNotNull(resolver.openOutputStream(uri)).use { source.copyTo(it) }
                        }
                        val video = draft.import(uri)
                        val previews = checkNotNull(video.previews)
                        check(settings.edit().putString("video", video.media.toString())
                            // Default import may transcode. Compare delivery with the actual queued bytes.
                            .putString("videoDigest", digest(draft.input.readBytes()))
                            .putLong("duration", checkNotNull(video.durationMillis))
                            .putString("thumb", digest(previews.thumbHash.toByteArray()))
                            .putString("small", digest(previews.thumbnail.toByteArray()))
                            .putString("large", digest(previews.poster.toByteArray())).commit())
                        draft.resume(video)
                    } finally {
                        check(resolver.delete(uri, null, null) == 1)
                    }
                }
                // Only journal the copy here. The next process must import and bind it.
                val copies = MessagingClient(app, sender, id).attachmentCopies
                val target = UUID.fromString(settings.getString("group", null))
                val job = copies.enqueue(room, attachment, target)
                check(copies.pending().single() == job && MessageOutbox(app, id).pending().isEmpty())
                // The same JobService must skip a paused sticker while advancing the other copy.
                val gif = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use { it.readBytes() }
                val image = peer.resources(other).upload(AttachmentUpload(target, "blink.gif", "image/gif"), gif)
                val peerQueue = MessageOutbox(app, other)
                val original = peer.withRealtime {
                    (peerQueue.deliver(it, peerQueue.enqueue(target, "", listOf(image))) as Delivery.Sent).message
                }
                val sticker = sender.stickers(id).save(target, original, image)
                val task = copies.enqueue(checkNotNull(sticker.importSource), target)
                check(copies.pause(task.id)?.paused == true)
                check(settings.edit().putString("destination", document.toString())
                    .putString("pausedSticker", task.id.toString()).commit())
                check(DeliveryJobs.schedule(app, id))
            }
            "cache" -> {
                val id = checkNotNull(sender.restore())
                val target = UUID.fromString(settings.getString("group", null))
                val feed = MessagingClient(app, sender, id)
                val sync = launch(Dispatchers.IO) { feed.run() }
                try {
                    withTimeout(30000) {
                        feed.state.first { it.online }
                        val query = FileQuery(FileCategory.IMAGE, "blink.gif", target)
                        feed.history.fileChanges.first { feed.history.files(query).entries.isNotEmpty() }
                    }
                } finally { sync.cancelAndJoin() }
                val preferences = DownloadNetwork(app, id)
                check(preferences.save(DownloadPolicy(automatic = setOf(FileCategory.IMAGE))))
                check(!DeliveryJobs.fillCache(app, DeliveryJobs.scope(checkNotNull(peer.restore()))))
                check(feed.history.originalUsage().cached == 0L)
                check(DeliveryJobs.schedule(app, id, cache = true))
                val request = checkNotNull(app.getSystemService(JobScheduler::class.java).getPendingJob(DeliveryJobs.CACHE_ID))
                check(request.isPersisted && request.service.className == CacheDownloadService::class.java.name)
            }
            "cached" -> {
                val id = checkNotNull(sender.restore())
                val target = UUID.fromString(settings.getString("group", null))
                val history = RoomHistory(app, id)
                val image = history.files(FileQuery(FileCategory.IMAGE, "blink.gif", target)).entries.single()
                check(image.cached && !image.retained)
                val expected = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use { it.readBytes() }
                check(history.originalUsage().cached == expected.size.toLong())
                check(history.files(FileQuery(FileCategory.FILE)).entries.none { it.cached })
                check(DownloadNetwork(app, id).save(DownloadPolicy()))
                check(history.originalUsage(Long.MAX_VALUE).removed == expected.size.toLong())
                check(!DeliveryJobs.fillCache(app, DeliveryJobs.scope(id)))
                check(history.originalUsage().cached == 0L)
            }
            "interrupt" -> {
                check(Build.VERSION.SDK_INT >= 29)
                val room = UUID.fromString(settings.getString("room", null))
                val restored = checkNotNull(sender.restore())
                check(AttachmentDraft(app, restored, room).pending() == null)
                val model = withContext(Dispatchers.Main) { NativeModel(app) }
                val id = checkNotNull(withTimeout(30000) { model.ui.first { it.id != null && it.online }.id })
                val group = UUID.fromString(settings.getString("group", null))
                val reply = UUID.fromString(settings.getString("reply", null))
                withContext(Dispatchers.Main) {
                    model.draft(group, richDraft(reply))
                    model.draft(room, MessageDraft(androidx.compose.ui.text.input.TextFieldValue("前台接管")))
                    model.leaveEditor(room, id)
                    model.leaveEditor(group, id)
                }
                withTimeout(5000) { while (MessageOutbox(app, id).drafts().size != 2) delay(30) }
                val resolver = app.contentResolver
                val uri = checkNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, "restart-$room.txt")
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }))
                try {
                    checkNotNull(resolver.openOutputStream(uri)).use { it.write(restartData()) }
                    val upload = withContext(Dispatchers.Main) {
                        checkNotNull(model.upload(room, uri) { done, total ->
                            check(done in 1 until total)
                            val draft = AttachmentDraft(app, id, room)
                            val command = runBlocking { checkNotNull(draft.scheduled()) }
                            check(settings.edit().putString("restartMedia", command.media.toString())
                                .putString("restartOperation", command.operation.toString()).commit())
                            check(resolver.delete(uri, null, null) == 1)
                            InstrumentationRegistry.getInstrumentation().sendStatus(2, android.os.Bundle().apply {
                                putString("boundary", "uploaded-part")
                            })
                            // Hold the transfer thread until the host kills this disposable installation.
                            Thread.sleep(30000)
                            error("Host did not stop the upload")
                        })
                    }
                    withTimeout(45000) { upload.join() }
                    error("Expected a process stop during the first part, notice=${model.ui.value.notice}")
                } finally {
                    resolver.delete(uri, null, null)
                }
            }
            "saved" -> {
                val id = checkNotNull(sender.restore())
                val other = checkNotNull(peer.restore())
                val room = UUID.fromString(settings.getString("room", null))
                val history = RoomHistory(app, other)
                check(DownloadQueue(app, id).pending().isEmpty())
                val copies = MessagingClient(app, sender, id).attachmentCopies
                val sticker = copies.pending().single()
                check(sticker.id.toString() == settings.getString("pausedSticker", null) && sticker.paused && sticker.sticker != null)
                check(copies.advance(sticker.id) == CopyResult.PAUSED)
                val copyTarget = UUID.fromString(settings.getString("group", null))
                peer.withRealtime { history.synchronize(it, copyTarget) }
                val imported = history.messages(copyTarget).single { it.media.isNotEmpty() && it.sender == id.user }
                check(imported.sender == id.user && imported.text.isEmpty() && imported.forwardedFrom == null)
                val copiedMedia = imported.media.single()
                check(copiedMedia.toString() != settings.getString("media", null))
                val importedBytes = java.io.ByteArrayOutputStream()
                peer.resources(other).downloadTo(copyTarget, imported.id, copiedMedia) { importedBytes }
                check(importedBytes.toByteArray().contentEquals(data))
                checkNotNull(copies.resume(sticker.id))
                withTimeout(30000) {
                    while (copies.advance(sticker.id) == CopyResult.WAITING) delay(250)
                }
                val queue = MessageOutbox(app, id)
                val queued = queue.pending().single()
                check(queued.clientId == sticker.id && copies.pending().isEmpty())
                val sent = sender.withRealtime { (queue.deliver(it, queued) as Delivery.Sent).message }
                peer.withRealtime { history.synchronize(it, copyTarget) }
                val received = history.messages(copyTarget).single { it.id == sent }
                val gif = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use { it.readBytes() }
                check(peer.resources(other).download(copyTarget, sent, received.media.single()).contentEquals(gif))
                if (Build.VERSION.SDK_INT >= 29) {
                    peer.withRealtime { history.synchronize(it, room) }
                    val media = UUID.fromString(settings.getString("video", null))
                    val rows = history.messages(room)
                    check(rows.size == 4)
                    val row = rows.single { it.media == listOf(media) }
                    val attachment = checkNotNull(row.attachments[media])
                    check(attachment.durationMillis == settings.getLong("duration", -1))
                    check(digest(checkNotNull(attachment.thumb).toByteArray()) == settings.getString("thumb", null))
                    val resources = peer.resources(other)
                    check(digest(resources.preview(room, row.id, media)) == settings.getString("small", null))
                    check(digest(resources.preview(room, row.id, media, large = true)) == settings.getString("large", null))
                    val copy = java.io.ByteArrayOutputStream()
                    resources.downloadTo(room, row.id, media) { copy }
                    check(digest(copy.toByteArray()) == settings.getString("videoDigest", null))
                }
                val destination = settings.getString("destination", null)
                check(app.contentResolver.persistedUriPermissions.none { it.uri.toString() == destination })
                val restart = if (Build.VERSION.SDK_INT >= 29) {
                    checkNotNull(AttachmentDraft(app, id, room).scheduled()).also {
                        check(it.media.toString() == settings.getString("restartMedia", null))
                        check(it.operation.toString() == settings.getString("restartOperation", null))
                    }
                } else null
                val interruptedRoom = UUID.randomUUID()
                val partial = AttachmentDraft(app, id, interruptedRoom).input
                val unrelated = AttachmentDraft(app, other, interruptedRoom).input
                for (file in listOf(partial, unrelated)) {
                    checkNotNull(file.parentFile).mkdirs()
                    file.writeText("interrupted")
                }
                val model = withContext(Dispatchers.Main) { NativeModel(app) }
                try {
                    withTimeout(30000) {
                        model.ui.first { it.id == id && it.online }
                        check(!partial.exists())
                        check(unrelated.readText() == "interrupted")
                        check(unrelated.delete())
                        if (restart != null) {
                            val draft = AttachmentDraft(app, id, room)
                            while (draft.pending() != null || MessageOutbox(app, id).pending().isNotEmpty()) delay(100)
                            peer.withRealtime { history.synchronize(it, room) }
                            val rows = history.messages(room)
                            check(rows.size == 5)
                            val row = rows.single { it.media == listOf(restart.media) }
                            val copy = java.io.ByteArrayOutputStream()
                            peer.resources(other).downloadTo(room, row.id, restart.media) { copy }
                            check(restartData().contentEquals(copy.toByteArray()))
                        }
                        val queued = CompletableDeferred<Unit>()
                        withContext(Dispatchers.Main) {
                            val send = if (restart == null) MessageDraft(androidx.compose.ui.text.input.TextFieldValue("前台接管"))
                            else {
                                val group = UUID.fromString(settings.getString("group", null))
                                val reply = UUID.fromString(settings.getString("reply", null))
                                check(model.draft(group) == richDraft(reply))
                                model.draft(room).also { check(it.text == "前台接管" && it.handles.isEmpty() && it.reply == null) }
                            }
                            model.send(room, send, null) {
                                queued.complete(Unit)
                            }
                        }
                        queued.await()
                        val drafts = MessageOutbox(app, id).drafts()
                        check(room !in drafts && drafts.size == if (restart == null) 0 else 1)
                        check(MessageOutbox(app, other).drafts().isEmpty())
                        val jobs = app.getSystemService(JobScheduler::class.java)
                        check(jobs.getPendingJob(DeliveryJobs.ID)?.extras?.getString("scope") == DeliveryJobs.scope(id))
                        while (MessageOutbox(app, id).pending().isNotEmpty()) delay(100)
                        peer.withRealtime { history.synchronize(it, room) }
                        check(history.messages(room).count { it.text == "前台接管" } == 1)
                        withContext(Dispatchers.Main) { model.signOut() }
                        model.ui.first { it.id == null && !it.starting }
                        check(MessageOutbox(app, id).drafts().isEmpty())
                        check(jobs.getPendingJob(DeliveryJobs.ID) == null)
                    }
                } finally {
                    model.viewModelScope.cancel()
                    model.viewModelScope.coroutineContext.job.join()
                }
                peer.signOut()
                check(!DeliveryJobs.deliver(app, DeliveryJobs.scope(id)))
            }
            else -> error("Invalid phase")
        }
        Unit
    }
}
