package com.composeim

import com.composeim.media.Render
import androidx.compose.foundation.layout.size
import androidx.compose.ui.unit.dp
import android.graphics.Bitmap
import android.provider.MediaStore
import androidx.compose.ui.test.*
import androidx.compose.ui.graphics.toPixelMap
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.cancel
import androidx.core.view.allViews
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class StickerTest : NativeUiFixture() {
    private fun enterConversation(room: UUID) {
        val row = hasTestTag("conversation-$room") and isEnabled()
        waitFor(row)
        rule.onNode(row).performClick()
    }

    @Test fun matching() {
        val long = "👩‍💻".repeat(16)
        check(stickerWords(listOf(" Café ", "cafe", "a\nb", long, long+"a", "x", "y", "z", "q")) ==
            listOf("Café", long, "x", "y", "z"))
        fun item(vararg words: String) = Sticker(UUID.randomUUID(), "image/png", 3, "0".repeat(64), words.toList(), 0)
        val exact = item("Café", "cafes")
        val list = List(10) { item("cafeteria") } + exact
        check(list.matchingStickers(" CAFE ") == listOf(exact) + list.take(7))
        check(list.matchingStickers(" ").isEmpty())
        check(list.matchingStickers("cafe", 500).size == 11)
        check(runCatching { exact.verify(byteArrayOf(1,2,3)) }.isFailure)
    }

    private fun png(color: Int) = java.io.ByteArrayOutputStream().apply {
        val image = Bitmap.createBitmap(100, 100, Bitmap.Config.ARGB_8888)
        image.eraseColor(color)
        check(image.compress(Bitmap.CompressFormat.PNG, 100, this))
    }.toByteArray()

    private fun screenPoint(label: String): androidx.compose.ui.geometry.Offset {
        val semantics = rule.onNodeWithContentDescription(label).fetchSemanticsNode()
        return rule.runOnIdle {
            semantics.layoutInfo.coordinates.localToScreen(
                androidx.compose.ui.geometry.Offset(semantics.size.width / 2f, semantics.size.height / 2f))
        }
    }

    private fun screenFrame(center: androidx.compose.ui.geometry.Offset): Int {
        val bitmap = checkNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
        return try {
            classify(androidx.compose.ui.graphics.Color(bitmap.getPixel(center.x.toInt(), center.y.toInt())))
        } finally { bitmap.recycle() }
    }

    private fun frame(label: String): Int {
        // Compose cannot capture a dialog window on Oreo.
        if (android.os.Build.VERSION.SDK_INT < 28) return screenFrame(screenPoint(label))
        val pixels = rule.onNodeWithContentDescription(label).captureToImage().toPixelMap()
        return classify(pixels[pixels.width / 2, pixels.height / 2])
    }

    private fun classify(color: androidx.compose.ui.graphics.Color): Int {
        return when {
            color.red > .85f && color.blue < .2f -> 1
            color.blue > .85f && color.red < .2f -> 2
            else -> 0
        }
    }

    private fun animated(label: String) {
        waitFor(hasContentDescription(label))
        var seen = 0
        rule.waitUntil(7000) {
            seen = seen or frame(label)
            seen == 3
        }
    }

    private fun stopped(label: String) {
        android.os.SystemClock.sleep(300)
        val before = frame(label)
        check(before != 0)
        repeat(5) {
            android.os.SystemClock.sleep(120)
            check(frame(label) == before)
        }
    }

    @Suppress("DEPRECATION")
    @Test fun legacyRenderer() {
        val movie = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use {
            checkNotNull(android.graphics.Movie.decodeStream(it))
        }
        val image = com.composeim.media.DisplayImage.Legacy(movie)
        val play = androidx.compose.runtime.mutableStateOf(false)
        rule.setContent { image.Render("兼容动图", androidx.compose.ui.Modifier.size(96.dp), play.value) }
        // Continuous software invalidations can keep Espresso busy on API 28.
        // Find the sample point while paused, then sample without waiting for idle.
        val center = screenPoint("兼容动图")
        rule.runOnUiThread { play.value = true }
        try {
            var seen = 0
            rule.waitUntil(7000) {
                seen = seen or screenFrame(center)
                seen == 3
            }
        } finally {
            rule.runOnUiThread { play.value = false }
        }
        stopped("兼容动图")
    }

    @Test fun pausedStickerRestoresBeforeSending() = pausedSticker(false)

    @Test fun libraryTracksTransfersCacheAndWithdrawal() = pausedSticker(true)

    private fun pausedSticker(library: Boolean) = fixture { context, name, account, peer ->
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "接收方")) }
        val sender = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "发送方")) }
        val bytes = png(android.graphics.Color.MAGENTA)
        val room = runBlocking {
            val a = account.contacts(owner)
            val b = peer.contacts(sender)
            a.change(a.prepare(a.state(sender.user), ContactAction.REQUEST))
            b.change(b.prepare(b.state(owner.user), ContactAction.ACCEPT))
            val room = b.openDirectRoom(ContactCommand(sender.user, owner.user, null, 0))
            val media = peer.resources(sender).upload(AttachmentUpload(room, "photo.png", "image/png"), bytes)
            val queue = MessageOutbox(context, sender)
            val message = peer.withRealtime { (queue.deliver(it, queue.enqueue(room, "", listOf(media))) as Delivery.Sent).message }
            val source = checkNotNull(account.stickers(owner).save(room, message, media).importSource)
            val copies = MessagingClient(context, account, owner).attachmentCopies
            val task = copies.enqueue(source, room)
            check(copies.pause(task.id)?.paused == true)
            room
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(30000) { model.ui.value.rooms.any { it.entry.room == room && it.status is ConversationStatus.Ready } }
            if (library) {
                fun back() {
                    waitFor(hasContentDescription("返回"))
                    rule.onNodeWithContentDescription("返回").performClick()
                }
                rule.waitUntil(20000) { model.ui.value.stickers.size == 1 }
                val sticker = model.ui.value.stickers.single()
                runBlocking {
                    checkNotNull(model.stickerPreview(sticker))
                    check(model.storage(System.currentTimeMillis() - 86400000L).shelf.cached == bytes.size.toLong())
                }
                tap("我的")
                tap("文件与存储")
                tap("传输任务")
                waitFor(hasText("已暂停复制（1 个）"))
                tap("取消复制")
                waitFor(hasText("暂无传输任务"))
                back()
                tap("下载与网络")
                tap("允许蜂窝网络下载")
                rule.waitUntil(10000) { !runBlocking { DownloadNetwork(context, owner).read().cellular } }
                check(runBlocking { DownloadNetwork(context, sender).read() == DownloadPolicy() })
                back()
                tap("下载与网络")
                waitFor(hasText("允许蜂窝网络下载") and isOff())
                tap("允许蜂窝网络下载")
                rule.waitUntil(10000) { runBlocking { DownloadNetwork(context, owner).read().cellular } }
                waitFor(hasText("图片") and isEnabled())
                tap("图片")
                rule.waitUntil(10000) { FileCategory.IMAGE in runBlocking { DownloadNetwork(context, owner).read().automatic } }
                val manager = checkNotNull(context.getSystemService(android.net.ConnectivityManager::class.java))
                val caps = manager.getNetworkCapabilities(manager.activeNetwork)
                if (caps != null && caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED) &&
                    caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_NOT_METERED) &&
                    !caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR)) {
                    rule.waitUntil(20000) { runBlocking { model.storage().originals.cached } == bytes.size.toLong() }
                }
                back()
                tap("管理存储空间")
                tap("调整缓存上限")
                waitFor(hasTestTag("quotaMB"))
                rule.onNodeWithTag("quotaMB").performTextReplacement("63")
                rule.onNodeWithText("保存上限").assertIsNotEnabled()
                rule.onNodeWithTag("quotaMB").performTextReplacement("50001")
                rule.onNodeWithText("保存上限").assertIsNotEnabled()
                rule.onNodeWithTag("quotaMB").performTextReplacement("64")
                tap("保存上限")
                waitFor(hasText("缓存上限已保存"))
                check(runBlocking { RoomHistory(context, owner).reviewCache().quota.bytes == 64_000_000L })
                check(runBlocking { RoomHistory(context, sender).reviewCache().quota == CacheQuota() })
                tap("全部")
                tap("清理缓存")
                tap("确认")
                waitFor(hasText("已释放", substring = true))
                runBlocking {
                    check(model.storage().shelf.cached == 0L)
                    check(model.storage().originals.cached == 0L)
                    checkNotNull(model.stickerPreview(sticker))
                    check(model.storage().shelf.cached == bytes.size.toLong())
                }
                back()
                tap("浏览文件")
                tap("视频")
                waitFor(hasText("没有匹配的文件"))
                tap("图片")
                waitFor(hasText("photo.png"))
                rule.onNode(hasSetTextAction()).performTextReplacement("PHOTO")
                tap("photo.png")
                tap("下载到本机")
                waitFor(hasText(" · 已缓存", substring = true))
                tap("photo.png")
                tap("打开原图")
                waitFor(hasContentDescription("附件原图"))
                rule.onNodeWithContentDescription("关闭预览").performClick()
                waitFor(hasText("已缓存，空间不足时可自动清理"))
                tap("保留在本机")
                waitFor(hasText(" · 已保留", substring = true))
                tap("仅本机保留")
                val history = RoomHistory(context, owner)
                val entry = runBlocking { history.files(FileQuery(retainedOnly = true)).entries.single() }
                check(runBlocking { model.storage(Long.MAX_VALUE).originals.retained == bytes.size.toLong() })
                val output = java.io.ByteArrayOutputStream()
                runBlocking { account.resources(owner).downloadTo(room, entry.message, entry.media) { output } }
                check(output.toByteArray().contentEquals(bytes))
                tap("photo.png")
                waitFor(hasText("取消保留"))
                rule.onNodeWithText("清理本机副本").assertDoesNotExist()
                tap("取消保留")
                waitFor(hasText("没有匹配的文件"))
                val released = runBlocking { history.originalUsage() }
                check(released.retained == 0L && released.cached == bytes.size.toLong())
                tap("仅本机保留")
                waitFor(hasText(" · 已缓存", substring = true))
                tap("photo.png")
                tap("清理本机副本")
                tap("取消")
                check(runBlocking { history.originalUsage().cached } == bytes.size.toLong())
                tap("清理本机副本")
                tap("清理")
                waitFor(hasText("已清理本机副本"))
                check(runBlocking { history.originalUsage().cached } == 0L)
                tap("photo.png")
                tap("保留在本机")
                waitFor(hasText(" · 已保留", substring = true))
                tap("photo.png")
                tap("查看原消息")
                rule.waitUntil(10000) { model.ui.value.messages.size == 1 }
                val row = model.ui.value.messages.single()
                waitFor(hasTestTag("message"))
                rule.onNodeWithContentDescription("查找聊天记录").performClick()
                tap("聊天文件")
                tap("同步本会话文件")
                waitFor(hasText("刷新聊天文件"))
                check(runBlocking { history.fileProgress(RoomFileQuery(room)) } == RoomFileProgress.COMPLETE)
                check(runBlocking { history.files(FileQuery(room = room)).entries.single().media } == entry.media)
                tap("图片")
                tap("同步本会话文件")
                waitFor(hasText("刷新聊天文件"))
                tap("photo.png")
                tap("查看原消息")
                waitFor(hasTestTag("message"))
                back()
                waitFor(hasText("photo.png"))
                runBlocking {
                    check(peer.mutations(sender).submit(Mutation(sender.user, room, row.id, row.revision,
                        MessageChange.Withdraw)) is MutationResult.Committed)
                }
                waitFor(hasText("没有匹配的文件"))
                rule.waitUntil(10000) { runBlocking { history.retainedBytes() } == 0L }
                check(model.ui.value.stickers.single().id == sticker.id)
                return@fixture
            }
            enterConversation(room)
            waitFor(hasText("已暂停复制（1 个）"))
            check(model.ui.value.copies.single().paused)
            check(runBlocking { MessageOutbox(context, owner).pending().isEmpty() })
            tap("继续复制")
            rule.waitUntil(20000) { model.ui.value.copies.isEmpty() && model.ui.value.messages.any { it.sender == owner.user } }
            val sent = model.ui.value.messages.single { it.sender == owner.user }
            check(runBlocking { peer.resources(sender).download(room, sent.id, sent.media.single()).contentEquals(bytes) })
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun gifPlayback() = directChat {
        val gif = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use { it.readBytes() }
        runBlocking {
            val media = peer.resources(sender).upload(AttachmentUpload(room, "blink.gif", "image/gif"), gif)
            val outbox = MessageOutbox(context, sender)
            val queued = outbox.enqueue(room, "动图", listOf(media))
            peer.withRealtime { check(outbox.deliver(it, queued) is Delivery.Sent) }
        }
        tap("播放动图")
        animated("附件动图")
        tap("暂停动图")
        stopped("附件动图")
        tap("继续播放")
        animated("附件动图")
        rule.onNodeWithContentDescription("关闭预览").performClick()
        animated("消息动图")
        val playing: () -> Boolean = rule.runOnIdle {
            val views = rule.activity.window.decorView.allViews
            if (android.os.Build.VERSION.SDK_INT < 28) {
                val view = views.filterIsInstance<com.composeim.media.LegacyGifView>().single { it.playing }
                view::playing
            } else {
                val drawable = views.filterIsInstance<android.widget.ImageView>()
                    .mapNotNull { it.drawable as? android.graphics.drawable.Animatable }.single { it.isRunning }
                drawable::isRunning
            }
        }
        rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
        rule.waitUntil(4000) { !rule.runOnUiThread { playing() } }
        rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
        animated("消息动图")
        tap("添加到表情包")
        rule.waitUntil(10000) { model.ui.value.stickers.size == 1 }
        val item = model.ui.value.stickers.single()
        check(item.type == "image/gif" && item.digest == stickerDigest(gif))
        check(item.importSource != null)
        val row = model.ui.value.messages.single()
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, row.id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        waitFor(hasText("消息已撤回"))
        rule.onNodeWithContentDescription("消息动图").assertDoesNotExist()
        rule.onNodeWithContentDescription("表情包").performClick()
        animated("发送表情 1")
        rule.onNodeWithContentDescription("发送表情 1").performClick()
        rule.waitUntil(20000) { model.ui.value.messages.any { it.sender == owner.user } }
        val sent = model.ui.value.messages.single { it.sender == owner.user }
        val media = sent.media.single()
        check(sent.attachments[media]?.type == "image/gif")
        check(runBlocking { peer.resources(sender).download(room, sent.id, media) }.contentEquals(gif))
        tap("播放动图")
        animated("附件动图")
        rule.onNodeWithContentDescription("关闭预览").performClick()
        animated("消息动图")
        tap("播放动图")
        animated("附件动图")
        tap("暂停动图")
        rule.onNodeWithContentDescription("关闭预览").performClick()
        rule.onNodeWithContentDescription("消息动图").assertDoesNotExist()

        // The local shelf still has the animated file, but the account no longer authorizes another send.
        val api = account.stickers(owner)
        runBlocking {
            val shelf = StickerShelf(context, owner, api)
            check(shelf.importSource(item) == item.importSource)
            check(shelf.file(item).readBytes().contentEquals(gif))
        }
        rule.onNodeWithTag("message").performTextInput("保留草稿")
        rule.onNodeWithContentDescription("表情包").performClick()
        // Opening the library refreshes it. Delete only once the user sees the selectable sticker.
        animated("发送表情 1")
        runBlocking { api.delete(item.id) }
        rule.onNodeWithContentDescription("发送表情 1").performClick()
        rule.waitUntil(15000) { model.ui.value.stickers.isEmpty() && model.ui.value.copies.isEmpty() }
        check(model.draft(room).text == "保留草稿")
        check(model.ui.value.messages.count { it.sender == owner.user } == 1)
        runBlocking {
            val feed = MessagingClient(context, account, owner)
            check(feed.attachmentCopies.pending().isEmpty())
            check(MessageOutbox(context, owner).pending().isEmpty())
        }
    }

    @Test fun collection() = directChat {
        val api = account.stickers(owner)
        val bytes = java.io.ByteArrayOutputStream().apply {
            val image = Bitmap.createBitmap(640, 640, Bitmap.Config.ARGB_8888)
            val random = java.util.Random(1)
            image.setPixels(IntArray(640 * 640) { random.nextInt() or 0xff000000.toInt() }, 0, 640, 0, 0, 640, 640)
            check(image.compress(Bitmap.CompressFormat.PNG, 100, this))
        }.toByteArray()
        check(bytes.size > 1024 * 1024)
        val (message, media) = runBlocking {
            val upload = peer.resources(sender).upload(AttachmentUpload(room, "photo.png", "image/png"), bytes)
            val outbox = MessageOutbox(context, sender)
            val queued = outbox.enqueue(room, "图片", listOf(upload))
            val sent = peer.withRealtime { outbox.deliver(it, queued) as Delivery.Sent }
            sent.message to upload
        }
        tap("添加到表情包")
        rule.waitUntil(10000) { model.ui.value.stickers.isNotEmpty() || model.ui.value.notice != null }
        val item = model.ui.value.stickers.singleOrNull() ?: error("Save failed ${model.ui.value.notice}")
        runBlocking {
            check(api.save(room, message, media) == item)
            check(api.list() == listOf(item))
            check(peer.stickers(sender).list().isEmpty())
            check(api.content(item).contentEquals(bytes))
        }
        fun clickIcon(label: String) {
            waitFor(hasContentDescription(label))
            rule.onNodeWithContentDescription(label).performClick()
        }
        rule.onNodeWithTag("message").performTextInput("保留草稿")
        clickIcon("表情包")
        tap("管理")
        waitFor(hasTestTag("stickerWords") and hasSetTextAction())
        rule.onNodeWithTag("stickerWords").performTextInput("Café")
        tap("保存快捷词")
        waitFor(hasText("Café"))
        clickIcon("发送表情 1")
        rule.waitUntil(20000) { model.ui.value.messages.size == 2 }
        check(model.draft(room).text == "保留草稿")
        val outgoing = model.ui.value.messages.first { it.sender == owner.user }
        check(outgoing.text.isEmpty())
        runBlocking {
            check(peer.resources(sender).download(room, outgoing.id, outgoing.media.single()).contentEquals(bytes))
            check(api.list().single().words == listOf("Café"))
        }
        rule.onNodeWithTag("message").performTextReplacement("cafe")
        clickIcon("快捷发送 Café")
        rule.waitUntil(20000) { model.ui.value.messages.size == 3 }
        check(model.draft(room).text.isEmpty())
        clickIcon("返回")
        tap("我的")
        tap("表情包")
        waitFor(hasTestTag("stickerSearch"))
        rule.onNodeWithTag("stickerSearch").performTextInput("xyz")
        waitFor(hasText("没有匹配的表情"))
        rule.onNodeWithTag("stickerSearch").performTextReplacement("CAFE")
        tap("Café")
        tap("删除表情")
        tap("确认删除")
        waitFor(hasText("还没有收藏的表情"))
        clickIcon("返回")
        tap("消息")
        enterConversation(room)
        waitFor(hasTestTag("message"))
        rule.waitUntil(10000) { runBlocking { api.list().isEmpty() } }
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            val resolver = context.contentResolver
            val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, android.content.ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, "test-$name.png")
                put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }))
            try {
                val red = png(android.graphics.Color.RED)
                checkNotNull(resolver.openOutputStream(uri)).use { it.write(red) }
                rule.runOnIdle { model.addSticker(uri) }
                rule.waitUntil(10000) { model.ui.value.stickers.size == 1 }
                check(runBlocking { api.list().isEmpty() })
                val local = runBlocking { model.storage(Long.MAX_VALUE).shelf }
                check(local.originals == red.size.toLong() && local.removed == 0L)
                clickIcon("表情包")
                clickIcon("发送表情 1")
                rule.waitUntil(20000) { model.ui.value.messages.size == 4 }
                rule.waitUntil(10000) { runBlocking { api.list().singleOrNull()?.digest == stickerDigest(red) } }
                val offline = StickerShelf(context, owner, api)
                runBlocking {
                    val saved = api.list().single()
                    offline.change(saved.id, listOf("red"))
                    val restart = StickerShelf(context, owner, api)
                    restart.refresh()
                    check(api.list().single().words == listOf("red"))
                    check(restart.file(saved).readBytes().contentEquals(red))
                    peer.signOut()
                    val second = peer.signIn("user_$name", password)
                    check(second.user == owner.user && second.device != owner.device)
                    val other = peer.stickers(second)
                    check(other.content(other.list().single()).contentEquals(red))
                    val blue = other.save(room, message, media)
                    restart.refresh()
                    check(restart.items.value.first().id == blue.id)
                    restart.change(saved.id)
                    restart.refresh()
                    check(other.list().first().id == saved.id)
                    other.delete(saved.id)
                    restart.refresh()
                    check(restart.items.value.single().id == blue.id)
                }
            } finally { resolver.delete(uri, null, null) }
        }
    }
}
