package com.composeim

import android.provider.MediaStore
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import androidx.exifinterface.media.ExifInterface
import com.composeim.media.imagePreviews
import com.composeim.media.decodeDisplayImage
import android.media.AudioManager
import android.media.AudioFocusRequest
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class VideoPlaybackTest : NativeUiFixture() {
    private fun withVideo(asset: String, checkImport: suspend (AttachmentDraft, android.net.Uri, ByteArray) -> Unit) {
        org.junit.Assume.assumeTrue(android.os.Build.VERSION.SDK_INT >= 29)
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val raw = instrumentation.context.assets.open(asset).use { it.readBytes() }
        val app = instrumentation.targetContext
        val resolver = app.contentResolver
        val uri = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, android.content.ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "test-${UUID.randomUUID()}.mp4")
            put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }))
        val draft = AttachmentDraft(app, Identity(UUID.randomUUID(), UUID.randomUUID()), UUID.randomUUID())
        try {
            checkNotNull(resolver.openOutputStream(uri)).use { it.write(raw) }
            runBlocking { checkImport(draft, uri, raw) }
        } finally {
            runBlocking { draft.clear() }
            resolver.delete(uri, null, null)
        }
    }

    @Test fun normalizeVideoAndPreserveOriginal() {
        withVideo("video-private.mp4") { draft, uri, raw ->
            draft.import(uri, originalVideo = true)
            check(draft.input.readBytes().contentEquals(raw))
            draft.clear()
            val video = draft.import(uri)
            check(video.contentType == "video/mp4" && video == draft.pending())
            check(checkNotNull(video.durationMillis) in 1400L..1800L)
            val previews = checkNotNull(video.previews)
            check(previews.width == 1280 && previews.height == 720) { "Dimensions ${previews.width} x ${previews.height}" }
            val extractor = android.media.MediaExtractor()
            try {
                extractor.setDataSource(draft.input.path)
                val tracks = (0 until extractor.trackCount).map { extractor.getTrackFormat(it).getString("mime") }
                check("video/avc" in tracks && "audio/mp4a-latm" in tracks)
            } finally { extractor.release() }
            val mp4 = draft.input.readBytes().toString(Charsets.ISO_8859_1)
            check("private-test-marker" !in mp4 && "+12.3456" !in mp4)
            check(mp4.indexOf("moov") in 1 until mp4.indexOf("mdat"))
        }
    }

    @Test fun rotatedVideoPreservesDisplayOrientation() {
        // The encoded frame is red on the left, blue on the right, rotated 90° counterclockwise.
        withVideo("video-rotated.mp4") { draft, uri, _ ->
            for (original in listOf(true, false)) {
                val previews = checkNotNull(draft.import(uri, originalVideo = original).previews)
                val expected = if (original) 810 to 1440 else 720 to 1280
                check(previews.width == expected.first && previews.height == expected.second) {
                    "original=$original dimensions=${previews.width}x${previews.height}"
                }
                val thumb = checkNotNull(BitmapFactory.decodeStream(previews.thumbnail.newInput()))
                check(thumb.height > thumb.width)
                val top = thumb.getPixel(thumb.width / 2, thumb.height / 4)
                val bottom = thumb.getPixel(thumb.width / 2, thumb.height * 3 / 4)
                check(Color.blue(top) > 200 && Color.red(bottom) > 200) {
                    "original=$original top=${top.toUInt().toString(16)} bottom=${bottom.toUInt().toString(16)}"
                }
                draft.clear()
            }
        }
    }

    @Test fun orientedPreviewAndOriginal() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val input = java.io.File.createTempFile("rotated", ".jpg", context.cacheDir)
        try {
            val original = Bitmap.createBitmap(800, 400, Bitmap.Config.ARGB_8888)
            original.eraseColor(Color.BLUE)
            input.outputStream().use { check(original.compress(Bitmap.CompressFormat.JPEG, 90, it)) }
            val exif = ExifInterface(input.path)
            exif.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
            exif.saveAttributes()
            val previews = checkNotNull(runBlocking { input.imagePreviews() })
            check(previews.width == 400 && previews.height == 800)
            val small = BitmapFactory.decodeStream(previews.thumbnail.newInput())
            check(small.width == 160 && small.height == 320)
            val display = checkNotNull(input.decodeDisplayImage())
            check(display.width == 400 && display.height == 800)
        } finally { input.delete() }
    }

    @Test fun compressionChoiceAndCancellation() {
        var sent: Boolean? = null
        var cancelled = false
        rule.setContent { VideoSendDialog({ cancelled = true }) { sent = it } }
        tap("压缩并发送")
        check(sent == false)
        tap("发送原视频")
        tap("发送")
        check(sent == true)
        tap("取消")
        check(cancelled)
    }

    @Test fun streamFailureDownloadsOnceAndReleasesFile() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val cache = instrumentation.targetContext.cacheDir
        fun playbackFiles() = cache.listFiles().orEmpty().filter { it.name.startsWith("playback-") }
        val prior = playbackFiles()
        val bytes = instrumentation.context.assets.open("seek.mp4").use { it.readBytes() }
        var opens = 0
        val downloads = java.util.concurrent.atomic.AtomicInteger()
        val showing = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent {
            if (showing.value) MediaPreview(open = {
                opens++
                throw java.io.IOException("Cannot stream")
            }, dismiss = { showing.value = false }, download = {
                it.write(bytes)
                if (downloads.incrementAndGet() == 1) throw java.io.IOException("Incomplete transfer")
            })
        }
        waitFor(hasText("重试"))
        check(downloads.get() == 1 && opens == 1 && playbackFiles() == prior)
        tap("重试")
        waitFor(hasTestTag("video-rendered"))
        waitFor(hasText("0:01 / 0:12"))
        check(downloads.get() == 2 && opens == 2 && playbackFiles() == prior)
        tap("暂停")
        rule.onNodeWithContentDescription("静音").performClick()
        rule.onNodeWithContentDescription("取消静音").performClick()
        for (rate in listOf("1×", "1.25×", "1.5×", "2×")) tap(rate)
        rule.onNodeWithText("1×").assertExists()
        rule.onNodeWithContentDescription("快退 10 秒").performClick()
        waitFor(hasText("0:00 / 0:12"))
        rule.onNodeWithContentDescription("快进 10 秒").performClick()
        waitFor(hasText("0:10 / 0:12"))
        tap("1×")
        tap("继续播放")
        waitFor(hasText("0:11 / 0:12"))
        tap("关闭视频")
        rule.waitForIdle()
        check(!showing.value && playbackFiles() == prior)
    }

    @Test fun retryReplayAndBack() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val bytes = instrumentation.context.assets.open("seek.mp4").use { it.readBytes() }
        val closed = java.util.concurrent.atomic.AtomicBoolean()
        var attempts = 0
        val showing = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent {
            if (showing.value) MediaPreview(open = {
                if (++attempts == 1) throw java.io.IOException("Unavailable")
                object : android.media.MediaDataSource() {
                    override fun getSize() = bytes.size.toLong()
                    override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
                        if (position >= bytes.size) return -1
                        val start = position.toInt()
                        val count = minOf(size, bytes.size - start)
                        bytes.copyInto(buffer, offset, start, start + count)
                        return count
                    }
                    override fun close() { closed.set(true) }
                }
            }, dismiss = { showing.value = false })
        }
        tap("重试")
        waitFor(hasTestTag("video-rendered"))
        val audio = checkNotNull(instrumentation.targetContext.getSystemService(AudioManager::class.java))
        val competing = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setOnAudioFocusChangeListener { }.build()
        try {
            check(audio.requestAudioFocus(competing) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED)
            waitFor(hasText("继续播放"))
        } finally { audio.abandonAudioFocusRequest(competing) }
        tap("继续播放")
        rule.onNodeWithContentDescription("视频进度").performSemanticsAction(SemanticsActions.SetProgress) { it(11000f) }
        tap("重新播放")
        waitFor(hasText("0:01 / 0:12"))
        instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        rule.waitUntil(10000) { closed.get() && !showing.value }
        check(attempts == 2)
    }

    @Test fun playSeekResumeAndWithdraw() = fixture { context, name, account, peer ->
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            tap("注册")
            enter("account", "user_$name")
            enter("password", UUID.randomUUID().toString())
            enter("handle", "id$name")
            enter("name", "播放测试")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            tap("联系人")
            val sender = runBlocking {
                val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "视频发送方"))
                val contacts = peer.contacts(other)
                contacts.change(contacts.prepare(contacts.state(checkNotNull(account.identity.value).user), ContactAction.REQUEST))
                other
            }
            acceptOnlyRequest()
            waitFor(hasContentDescription("发消息"))
            rule.onNodeWithContentDescription("发消息").performClick()
            waitFor(hasTestTag("message"))
            val room = checkNotNull(model.ui.value.selected)
            // A trailing MP4 free box lets us exercise nonsequential reads without a large binary fixture.
            val media = InstrumentationRegistry.getInstrumentation().context.assets.open("seek.mp4").use { it.readBytes() }
            val bytes = java.nio.ByteBuffer.allocate(media.size + 4 * 1024 * 1024)
                .put(media).putInt(4 * 1024 * 1024).put("free".encodeToByteArray()).array()
            var variants: AttachmentPreviews? = null
            var duration = 12000L
            val id = runBlocking {
                val upload = if (android.os.Build.VERSION.SDK_INT >= 29) {
                    val draft = AttachmentDraft(context, sender, room)
                    val resolver = context.contentResolver
                    val values = android.content.ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, "seek-$name.mp4")
                        put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val uri = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values))
                    try {
                        checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
                        val command = draft.import(uri, originalVideo = true)
                        // Android may include AAC encoder padding. The receiver must retain the exact measured value.
                        duration = checkNotNull(command.durationMillis)
                        check(duration in 12000L..12050L) { "Duration $duration" }
                        variants = checkNotNull(command.previews)
                        check(draft.pending() == command)
                        peer.resources(sender).uploadFile(command, draft.input)
                    } finally {
                        draft.clear()
                        check(resolver.delete(uri, null, null) == 1)
                    }
                } else peer.resources(sender).upload(AttachmentUpload(room, "seek.mp4", "video/mp4", durationMillis = 12000), bytes)
                val outbox = MessageOutbox(context, sender)
                val item = outbox.enqueue(room, "测试视频", listOf(upload))
                peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
                upload
            }
            waitFor(hasText("播放视频"))
            val row = model.ui.value.messages.single { id in it.media }
            check(row.attachments[id]?.durationMillis == duration)
            android.util.Log.i("IMPlaybackTest", "duration=$duration")
            variants?.let { sent ->
                waitFor(hasContentDescription("视频封面"))
                check(row.attachments[id]?.thumb == sent.thumbHash)
                check(sent.width == 160 && sent.height == 90)
                val resources = account.resources(checkNotNull(account.identity.value))
                runBlocking {
                    check(resources.preview(room, row.id, id).contentEquals(sent.thumbnail.toByteArray()))
                    check(resources.preview(room, row.id, id, large = true).contentEquals(sent.poster.toByteArray()))
                }
            }
            val source = runBlocking { account.resources(checkNotNull(account.identity.value)).playback(room, row.id, id) }
            source.use {
                check(it.size == bytes.size.toLong())
                val output = ByteArray(70)
                for (start in listOf(bytes.size - 31, 1048570, 0)) {
                    val size = minOf(64, bytes.size - start)
                    check(it.readAt(start.toLong(), output, 3, 64) == size)
                    check(output.copyOfRange(3, 3 + size).contentEquals(bytes.copyOfRange(start, start + size)))
                }
                check(it.readAt(it.size, output, 0, 8) == -1)
            }
            check(runCatching { source.readAt(0, ByteArray(1), 0, 1) }.exceptionOrNull() is java.io.IOException)
            tap("播放视频")
            waitFor(hasTestTag("video-rendered"))
            waitFor(hasText("0:01 / 0:12"))
            tap("暂停")
            rule.onNodeWithContentDescription("视频进度").performSemanticsAction(SemanticsActions.SetProgress) { it(6000f) }
            waitFor(hasText("0:06 / 0:12"))
            rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
            rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
            waitFor(hasText("继续播放"))
            rule.onNodeWithText("0:06 / 0:12").assertIsDisplayed()
            tap("继续播放")
            waitFor(hasText("0:07 / 0:12"))
            rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
            rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
            waitFor(hasText("0:08 / 0:12"))
            tap("关闭视频")
            rule.onNodeWithText("播放视频").assertIsDisplayed()
            check(model.ui.value.selected == room)
            tap("播放视频")
            waitFor(hasTestTag("video-rendered"))
            runBlocking {
                check(peer.mutations(sender).submit(Mutation(sender.user, room, row.id, row.revision,
                    MessageChange.Withdraw)) is MutationResult.Committed)
            }
            waitFor(hasText("消息已撤回"))
            rule.onNodeWithText("关闭视频").assertDoesNotExist()
            rule.onNodeWithText("播放视频").assertDoesNotExist()

            if (android.os.Build.VERSION.SDK_INT >= 29) {
                val imageID = runBlocking {
                    val image = Bitmap.createBitmap(1800, 900, Bitmap.Config.ARGB_8888)
                    image.eraseColor(Color.TRANSPARENT)
                    android.graphics.Canvas(image).drawColor(Color.argb(128, 0, 0, 255))
                    val draft = AttachmentDraft(context, sender, room)
                    val values = android.content.ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, "alpha-$name.png")
                        put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val resolver = context.contentResolver
                    val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
                    try {
                        checkNotNull(resolver.openOutputStream(uri)).use { check(image.compress(Bitmap.CompressFormat.PNG, 100, it)) }
                        val command = draft.import(uri)
                        check(draft.pending() == command)
                        val previews = checkNotNull(command.previews)
                        val poster = BitmapFactory.decodeStream(previews.poster.newInput())
                        val small = BitmapFactory.decodeStream(previews.thumbnail.newInput())
                        check(poster.width == 1280 && poster.height == 640 && small.width == 320 && small.height == 160)
                        for (variant in listOf(poster, small)) {
                            val pixel = variant.getPixel(1, 1)
                            check(Color.red(pixel) in 120..134 && Color.green(pixel) in 120..134 && Color.blue(pixel) >= 248)
                        }
                        val upload = peer.resources(sender).uploadFile(command, draft.input)
                        val outbox = MessageOutbox(context, sender)
                        val item = outbox.enqueue(room, "图片预览测试", listOf(upload))
                        peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
                        upload
                    } finally {
                        draft.clear()
                        check(resolver.delete(uri, null, null) == 1)
                    }
                }
                waitFor(hasContentDescription("图片缩略图"))
                val photo = model.ui.value.messages.single { imageID in it.media }
                tap("预览图片")
                waitFor(hasContentDescription("附件预览"))
                tap("查看原图")
                waitFor(hasContentDescription("附件原图"))
                runBlocking {
                    check(peer.mutations(sender).submit(Mutation(sender.user, room, photo.id, photo.revision,
                        MessageChange.Withdraw)) is MutationResult.Committed)
                }
                rule.waitUntil(20000) { model.ui.value.messages.single { it.id == photo.id }.withdrawn }
                rule.waitForIdle()
                rule.onNodeWithContentDescription("关闭预览").assertDoesNotExist()
                rule.onNodeWithText("预览图片").assertDoesNotExist()

                // Send with the normal compression path, then verify the recipient's actual bytes.
                val resolver = context.contentResolver
                val clip = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, android.content.ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, "movie-$name.mp4")
                    put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }))
                try {
                    InstrumentationRegistry.getInstrumentation().context.assets.open("video-private.mp4").use { input ->
                        checkNotNull(resolver.openOutputStream(clip)).use { input.copyTo(it) }
                    }
                    selectVideo(clip)
                    tap("发送原视频")
                    tap("取消")
                    rule.waitForIdle()
                    check(room !in model.ui.value.activeUploads && model.ui.value.attachment == null)
                    selectVideo(clip)
                    tap("压缩并发送")
                    rule.waitUntil(45000) {
                        model.ui.value.messages.any { it.sender != sender.user && it.attachments.values.any { file -> file.type == "video/mp4" } }
                    }
                    val sent = model.ui.value.messages.single { it.sender != sender.user && it.media.isNotEmpty() && !it.withdrawn }
                    val remote = runBlocking { peer.resources(sender).download(room, sent.id, sent.media.single()) }
                    val content = remote.toString(Charsets.ISO_8859_1)
                    check("private-test-marker" !in content && "+12.3456" !in content)
                    check(content.indexOf("moov") in 1 until content.indexOf("mdat"))
                    waitFor(hasContentDescription("视频封面"))
                    rule.onNodeWithContentDescription("视频封面").performScrollTo().performClick()
                    waitFor(hasTestTag("video-rendered"))
                    tap("关闭视频")
                } finally { resolver.delete(clip, null, null) }
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
