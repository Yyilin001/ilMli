package com.composeim

import android.app.Activity
import android.app.Application
import android.app.Instrumentation
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import android.provider.MediaStore
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.net.Socket
import java.net.InetAddress
import javax.net.ssl.SSLSocketFactory
import java.util.concurrent.atomic.AtomicReference
import java.net.URL
import java.security.KeyStore
import java.security.cert.CertificateFactory
import java.util.Base64
import java.util.UUID
import javax.net.ssl.TrustManagerFactory
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test

abstract class NativeUiFixture {
    // Queue effects on the Compose test clock. An I/O completion must not run a frame on its worker.
    @OptIn(ExperimentalTestApi::class)
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>(effectContext = StandardTestDispatcher())

    protected fun verifyDialogCapture(scenario: ActivityScenario<MainActivity>, name: String) {
        if (android.os.Build.VERSION.SDK_INT >= 33) return capture(name)
        // Legacy Overview protection secures the Activity underneath a focused dialog.
        rule.waitForIdle()
        check(rule.onAllNodes(isDialog()).fetchSemanticsNodes().isNotEmpty())
        scenario.onActivity { activity ->
            check(!activity.hasWindowFocus())
            check(activity.window.attributes.flags and android.view.WindowManager.LayoutParams.FLAG_SECURE != 0)
        }
        val image = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()
        try {
            check(image == null) { "Expected protected display capture to fail for $name" }
        } finally {
            image?.recycle()
        }
    }

    protected fun capture(name: String) {
        val dir = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir") ?: return
        rule.waitForIdle()
        val image = checkNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
        try {
            java.io.File(dir, "$name.png").outputStream().use { check(image.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)) }
        } finally { image.recycle() }
    }

    internal fun withMainActivity(context: Application, model: NativeModel, block: (ActivityScenario<MainActivity>) -> Unit) {
        // Install the ephemeral TLS client in the Activity store before its first viewModels lookup.
        val callback = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityPreCreated(activity: Activity, savedInstanceState: Bundle?) {
                if (activity is MainActivity) {
                    val factory = object : ViewModelProvider.Factory {
                        @Suppress("UNCHECKED_CAST")
                        override fun <T : ViewModel> create(modelClass: Class<T>): T = model as T
                    }
                    check(ViewModelProvider(activity, factory)[NativeModel::class.java] === model)
                }
            }
            override fun onActivityCreated(activity: Activity, state: Bundle?) {}
            override fun onActivityStarted(activity: Activity) {}
            override fun onActivityResumed(activity: Activity) {}
            override fun onActivityPaused(activity: Activity) {}
            override fun onActivityStopped(activity: Activity) {}
            override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) {}
            override fun onActivityDestroyed(activity: Activity) {}
        }
        context.registerActivityLifecycleCallbacks(callback)
        try {
            ActivityScenario.launch(MainActivity::class.java).use(block)
        } finally {
            context.unregisterActivityLifecycleCallbacks(callback)
        }
    }

    protected fun verifyPdfPage(number: Int) {
        waitFor(hasText("第 $number 页，共 2 页"))
        val pixels = rule.onNodeWithContentDescription("PDF 第 $number 页").captureToImage().toPixelMap()
        val color = pixels[pixels.width / 2, pixels.height / 2]
        check(if (number == 1) color.red > .9 && color.blue < .1 else color.blue > .9 && color.red < .1)
    }

    protected fun useAppWindow() {
        rule.runOnUiThread {
            rule.activity.enableEdgeToEdge()
            rule.activity.window.setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        }
    }

    protected fun waitFor(matcher: SemanticsMatcher) {
        rule.waitUntil(20000) { rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }
        rule.waitForIdle()
    }

    protected fun requestCounts(incoming: Int, outgoing: Int) {
        waitFor(hasTestTag("friend-requests") and hasStateDescription("收到 $incoming 条申请，已发出 $outgoing 条申请"))
    }

    protected fun leaveRequests() {
        waitFor(hasText("暂无好友申请"))
        rule.onNodeWithContentDescription("返回").performClick()
        requestCounts(0, 0)
    }

    protected fun acceptOnlyRequest() {
        requestCounts(1, 0)
        tap("新的朋友")
        waitFor(hasText("收到的申请 · 1"))
        tap("接受")
        leaveRequests()
    }

    protected fun tap(text: String) {
        waitFor(hasText(text))
        rule.onNodeWithText(text).performClick()
    }

    // Exercise the actual launcher and result callback without relying on a particular DocumentsUI.
    protected fun selectVideo(uri: android.net.Uri) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val filter = IntentFilter(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            addDataType("*/*")
        }
        val result = Instrumentation.ActivityResult(Activity.RESULT_OK, Intent().setData(uri))
        val monitor = instrumentation.addMonitor(filter, result, true)
        try {
            rule.onNodeWithContentDescription("发送附件").assertIsEnabled().performClick()
            check(monitor.hits == 1)
            waitFor(hasText("压缩并发送"))
        } finally {
            instrumentation.removeMonitor(monitor)
        }
    }

    protected fun enter(tag: String, text: String) {
        rule.onNodeWithTag(tag).performScrollTo().performTextInput(text)
    }

    protected fun trustManager(): javax.net.ssl.X509TrustManager {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("loopbackCA"))
        val ca = Base64.getDecoder().decode(args.getString("loopbackCA"))
        val certificate = CertificateFactory.getInstance("X.509").generateCertificate(ca.inputStream())
        val trust = KeyStore.getInstance(KeyStore.getDefaultType()).apply {
            load(null)
            setCertificateEntry("ephemeral", certificate)
        }
        val managers = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(trust) }
        return managers.trustManagers.filterIsInstance<javax.net.ssl.X509TrustManager>().single()
    }

    protected open fun fixtureTls(tls: javax.net.ssl.SSLSocketFactory, gatewayPort: Int) = tls

    internal class DirectChat(val context: Application, val name: String, val account: AccountClient, val peer: AccountClient,
        val model: NativeModel, val sender: Identity, val owner: Identity, val room: UUID, val password: String)

    internal fun directChat(block: DirectChat.() -> Unit) = fixture { context, name, account, peer ->
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            tap("注册")
            enter("account", "user_$name")
            val password = UUID.randomUUID().toString()
            enter("password", password)
            enter("handle", "id$name")
            enter("name", "媒体测试")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            tap("联系人")
            val sender = runBlocking {
                val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "媒体发送方"))
                val contacts = peer.contacts(other)
                contacts.change(contacts.prepare(contacts.state(checkNotNull(account.identity.value).user), ContactAction.REQUEST))
                other
            }
            acceptOnlyRequest()
            waitFor(hasContentDescription("发消息"))
            rule.onNodeWithContentDescription("发消息").performClick()
            waitFor(hasTestTag("message"))
            val room = checkNotNull(model.ui.value.selected)
            val owner = checkNotNull(account.identity.value)
            DirectChat(context, name, account, peer, model, sender, owner, room, password).block()
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    protected fun fixture(block: (Application, String, AccountClient, AccountClient) -> Unit) {
        val args = InstrumentationRegistry.getArguments()
        val tls = AccountClient.realtimeSocketFactory(arrayOf(trustManager()))
        val name = UUID.randomUUID().toString().replace("-", "").take(12)
        val context = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as Application
        val origin = "https://localhost:" + args.getString("accountPort")!!.toInt()
        fun client(suffix: String) = AccountClient.create(context, URL(origin + suffix), "localhost", args.getString("gatewayPort")!!.toInt(), tls)
        val port = args.getString("gatewayPort")!!.toInt()
        val account = AccountClient.create(context, URL(origin), "localhost", port, fixtureTls(tls, port))
        val peer = client("/")
        try { block(context, name, account, peer) }
        finally { runBlocking { peer.signOut() } }
    }

}

class IosGroupPeerTest : NativeUiFixture() {
    @Test fun exchange() = fixture { context, name, account, _ ->
        val args = InstrumentationRegistry.getArguments()
        val key = checkNotNull(args.getString("fixture"))
        require(key.matches(Regex("[a-f0-9]{32}")))
        val group = checkNotNull(args.getString("groupTitle"))
        val descriptor = InstrumentationRegistry.getInstrumentation().uiAutomation
            .executeShellCommand("cat /data/local/tmp/im-group-$key")
        val url = android.os.ParcelFileDescriptor.AutoCloseInputStream(descriptor).bufferedReader().use { it.readText().trim() }
        val model = NativeModel(context, account)
        try {
            rule.runOnUiThread { model.invitationLink(url) }
            rule.setContent { NativeApp(model) }
            tap("注册")
            enter("account", "user_$name")
            enter("password", UUID.randomUUID().toString())
            enter("handle", "id$name")
            enter("name", "Android 组员")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            waitFor(hasText(group))
            rule.onNodeWithTag("join-note").performTextInput("Android")
            tap("申请加入")
            tap("确认")
            waitFor(hasText("等待管理员审批"))
            tap("关闭")
            rule.waitUntil(150000) { rule.onAllNodesWithText(group).fetchSemanticsNodes().isNotEmpty() }
            tap(group)
            waitFor(hasTestTag("message"))
            rule.onNodeWithTag("toggle-mentions").performClick()
            rule.onNodeWithTag("mentions").performTextInput("@" + checkNotNull(args.getString("ownerHandle")))
            rule.onNodeWithTag("message").performTextInput("Hello from Android")
            rule.onNodeWithContentDescription("发送").performClick()
            if (args.getString("macGroup") == "true") {
                val initial = runBlocking { model.permissions(checkNotNull(model.ui.value.selected)) }
                check(GroupPermission.SEND_MESSAGES in initial && GroupPermission.PIN_MESSAGES !in initial &&
                    GroupPermission.MANAGE_ANNOUNCEMENTS !in initial && GroupPermission.INVITE_MEMBERS !in initial)
            }
            rule.waitUntil(if (args.getString("macGroup") == "true") 360000 else 150000) {
                model.ui.value.messages.any { it.text == "Hello from iOS" }
            }
            waitFor(hasText("Hello from iOS"))
            val messages = model.ui.value.messages
            val sent = messages.single { it.text == "Hello from Android" }
            val reply = messages.single { it.text == "Hello from iOS" }
            check(sent.mentions == listOf(MentionTarget.User(reply.sender)))
            check(sent.sender == model.ui.value.id?.user && reply.sender != sent.sender && reply.sequence > sent.sequence)
            if (args.getString("macGroup") == "true") {
                val room = checkNotNull(model.ui.value.selected)
                val admin = account.groupAdmin(checkNotNull(model.ui.value.id))
                fun awaitGroupPermissions(granted: Boolean) = runBlocking {
                    kotlinx.coroutines.withTimeout(240000) {
                        while (true) {
                            val permissions = model.permissions(room)
                            if (GroupPermission.SEND_MESSAGES in permissions &&
                                (GroupPermission.PIN_MESSAGES in permissions) == granted &&
                                (GroupPermission.MANAGE_ANNOUNCEMENTS in permissions) == granted &&
                                (GroupPermission.INVITE_MEMBERS in permissions) == granted) break
                            kotlinx.coroutines.delay(750)
                        }
                    }
                }
                awaitGroupPermissions(true)
                val invitations = account.invitations(checkNotNull(model.ui.value.id))
                val (membership, created) = runBlocking {
                    val revision = invitations.revision(room)
                    val original = invitations.links(room).single()
                    val result = invitations.apply(InviteCommand(room, InviteAction.Create(revision)))
                    check(result is InviteResult.Saved)
                    check(invitations.links(room).map { it.id }.toSet() == setOf(original.id, result.id))
                    revision to result.id
                }
                // The policy RPC may finish while the directory snapshot is still retrying.
                rule.waitUntil(30000) {
                    val current = model.ui.value
                    current.messages.any { it.id == reply.id } &&
                        current.rooms.any { it.entry.room == room && it.status is ConversationStatus.Ready } &&
                        rule.onNodeWithText("Hello from iOS").isDisplayed()
                }
                rule.onNodeWithText("Hello from iOS").performTouchInput { longClick() }
                tap("置顶消息")
                waitFor(hasText("置顶消息") and hasAnyAncestor(isDialog()))
                tap("确认")
                rule.waitUntil(30000) { reply.id in model.ui.value.board.pinned }
                fun checkPinBadge(pinned: Boolean) {
                    val body = hasText("Hello from iOS") and SemanticsMatcher("置顶状态与气泡一致") {
                        val metadata = it.config.getOrNull(SemanticsProperties.StateDescription)
                        metadata != null && metadata.contains("已置顶") == pinned
                    }
                    // A composed row can be outside the viewport after the badge changes its height.
                    rule.onNodeWithTag("chat-history").performScrollToKey(reply.id.toString())
                    try {
                        rule.waitUntil(15000) { rule.onNode(body).isDisplayed() }
                    } catch (failure: ComposeTimeoutException) {
                        capture("group-pin-visibility-failure")
                        val history = rule.onNodeWithTag("chat-history").fetchSemanticsNode().boundsInRoot
                        val bubbles = rule.onAllNodes(hasText("Hello from iOS")).fetchSemanticsNodes()
                        throw AssertionError("Pinned=$pinned, history=$history, replies=" +
                            bubbles.map { it.boundsInRoot to it.config.getOrNull(SemanticsProperties.StateDescription) }, failure)
                    }
                    rule.onNode(body).assertIsDisplayed()
                    val badge = rule.onNodeWithText("已置顶", useUnmergedTree = true)
                    if (pinned) badge.assertIsDisplayed() else badge.assertDoesNotExist()
                }
                checkPinBadge(true)
                rule.onNodeWithContentDescription("群成员").performClick()
                waitFor(hasText("编辑公告"))
                val grantedRevision = checkNotNull(model.ui.value.policy).revision
                tap("编辑公告")
                rule.onNodeWithTag("edit-value").performTextInput("Android group notice")
                tap("保存")
                tap("确认")
                rule.waitUntil(30000) {
                    val current = model.ui.value
                    current.board.body == "Android group notice" && current.board.revision > 0 && current.pendingGroup == null
                }
                val published = model.ui.value.board
                // Leave the panel open while the owner revokes all three permissions.
                rule.waitUntil(60000) {
                    val current = model.ui.value
                    current.messages.any { it.text == "Mac restored permissions" } &&
                        current.board.policyRevision > grantedRevision &&
                        current.policy?.revision == current.board.policyRevision
                }
                check(model.ui.value.policy?.membership == membership)
                waitFor(hasText("Android group notice"))
                rule.onNodeWithText("编辑公告").assertDoesNotExist()
                tap("关闭")
                waitFor(hasText("公告 · Android group notice"))
                val broadcast = model.ui.value.messages.single { it.text == "Mac restored permissions" }
                check(broadcast.sender == reply.sender && broadcast.mentions == listOf(MentionTarget.Everyone))
                waitFor(hasText("提及所有人"))
                awaitGroupPermissions(false)
                runBlocking {
                    for (action in listOf(InviteAction.Revoke(created, membership), InviteAction.Create(membership))) {
                        val denied = invitations.apply(InviteCommand(room, action))
                        check(denied == InviteResult.Rejected("permissionDenied")) { "Unexpected invite result: $denied" }
                    }
                    check(invitations.pending().isEmpty())
                    val overwrite = GroupEdit.Announcement("Denied notice", published.revision)
                    check(admin.apply(GroupCommand(room, overwrite)) == GroupResult.Rejected("permissionDenied"))
                    check(model.ui.value.board.body == published.body && model.ui.value.board.revision == published.revision)
                    val denied = runCatching { admin.pinChange(room, reply.id) }.exceptionOrNull()
                    check(denied is AccountFailure && denied.status == 403)
                    val history = RoomHistory(context, checkNotNull(model.ui.value.id))
                    val head = history.coverage(room).through
                    check(head >= reply.sequence)
                    val result = admin.apply(GroupCommand(room, GroupEdit.Pin(reply.id, false, head)))
                    check(result == GroupResult.Rejected("permissionDenied")) { "Unexpected unpin result: $result" }
                    check(admin.pending().isEmpty())
                }
                rule.onNodeWithTag("message").performTextInput("Android confirmed revocation")
                rule.onNodeWithContentDescription("发送").performClick()
                rule.waitUntil(30000) { model.ui.value.messages.any { it.text == "Android confirmed revocation" } }
                // Return to reading mode before checking the original reply in the reverse list.
                val ime = WindowInsetsCompat.Type.ime()
                rule.runOnIdle {
                    val window = rule.activity.window
                    WindowCompat.getInsetsController(window, window.decorView).hide(ime)
                }
                rule.waitUntil(10000) {
                    rule.runOnUiThread {
                        ViewCompat.getRootWindowInsets(rule.activity.window.decorView)?.isVisible(ime) == false
                    }
                }
                check(reply.id in model.ui.value.board.pinned)
                val viewer = checkNotNull(model.ui.value.id)
                val cache = RoomHistory(context, viewer)
                val query = com.composeim.search.SearchRequest("Hello from iOS", group = room.toString())
                runBlocking {
                    check(cache.withSearch { search(query) }.hits.single().document.id == reply.id.toString())
                    val board = cache.board(room)
                    check(reply.id in board.pinned && board.body == published.body)
                }
                rule.waitUntil(120000) {
                    val current = model.ui.value
                    current.messages.any { it.id == reply.id } && reply.id !in current.board.pinned
                }
                checkPinBadge(false)
                runBlocking { check(reply.id !in cache.board(room).pinned) }
                rule.waitUntil(120000) {
                    val board = model.ui.value.board
                    board.revision == published.revision + 1 && board.body == "Mac updated notice"
                }
                waitFor(hasText("公告 · Mac updated notice"))
                runBlocking { check(cache.board(room).body == "Mac updated notice") }
                val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
                val deadline = android.os.SystemClock.elapsedRealtime() + 180_000
                while (true) {
                    val signal = automation.executeShellCommand("cat /data/local/tmp/im-group-$key-leave")
                    if (android.os.ParcelFileDescriptor.AutoCloseInputStream(signal).bufferedReader().use { it.readLine() } == "ready") break
                    check(android.os.SystemClock.elapsedRealtime() < deadline) { "iOS transfer sheet did not appear" }
                    Thread.sleep(400)
                }
                rule.onNodeWithContentDescription("群成员").performClick()
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithTag("group-members").performScrollToNode(hasText("退出群聊"))
                tap("退出群聊")
                tap("确认")
                rule.waitUntil(30000) { model.ui.value.selected == null && model.ui.value.rooms.none { it.entry.room == room } }
                runBlocking {
                    check(admin.pending().isEmpty())
                    val personal = PersonalSync(context, viewer)
                    kotlinx.coroutines.withTimeout(25000) {
                        while (personal.conversationDetails()[room]?.groupRevoked != true) kotlinx.coroutines.delay(150)
                    }
                    check(cache.messages(room).isEmpty() && cache.board(room) == GroupBoard())
                    check(cache.coverage(room).through == 0L)
                    check(cache.withSearch { search(query) }.hits.isEmpty())
                }
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}

class ApplePeerTest : NativeUiFixture() {
    private fun exchangePdf(model: NativeModel, room: UUID, sender: UUID, platform: String, nonce: String,
        group: Boolean = false) {
        val title = if (group) "$platform group PDF" else "$platform PDF"
        val stage = if (group) "group-pdf" else "pdf"
        rule.waitUntil(120000) { model.ui.value.messages.any { it.sender == sender && it.text == title } }
        val incoming = model.ui.value.messages.single { it.text == title }
        check(incoming.attachments[incoming.media.single()]?.type == "application/pdf")
        waitFor(hasText("查看 PDF"))
        rule.onNodeWithText("查看 PDF").performScrollTo().performClick()
        verifyPdfPage(1)
        tap("下一页")
        verifyPdfPage(2)
        if (!group) tap("关闭预览")
        val resolver = InstrumentationRegistry.getInstrumentation().targetContext.contentResolver
        val uri = checkNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, android.content.ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "android-$nonce.pdf")
            put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }))
        try {
            checkNotNull(resolver.openOutputStream(uri)).use { it.write(twoPagePdf(blueFirst = true)) }
            rule.waitUntil(15000) { room !in model.ui.value.activeUploads && model.ui.value.attachment == null }
            val outbox = MessageOutbox(InstrumentationRegistry.getInstrumentation().targetContext, checkNotNull(model.ui.value.id))
            fun snapshot(): String = runBlocking {
                val ui = model.ui.value
                val pending = outbox.pending().count { it.room == room }
                val rejected = outbox.failed().filter { it.message.room == room }.map { it.reason }
                "$stage pending=$pending rejected=$rejected online=${ui.online} draft=${ui.attachment != null} messages=${ui.messages.size}"
            }
            val job = rule.runOnUiThread {
                checkNotNull(model.upload(room, uri, onImported = {
                    android.util.Log.i("IMAppleFixture", "$nonce $stage imported")
                }) { done, total ->
                    if (done == total) android.util.Log.i("IMAppleFixture", "$nonce $stage uploaded")
                })
            }
            rule.waitUntil(90000) { job.isCompleted }
            android.util.Log.i("IMAppleFixture", "$nonce " + snapshot())
            check(!job.isCancelled && model.ui.value.attachment == null) { "PDF upload did not finish: " + snapshot() }
            fun reply(row: RoomMessage) = row.sender == model.ui.value.id?.user &&
                row.attachments.values.singleOrNull()?.type == "application/pdf"
            try {
                rule.waitUntil(30000) {
                    val ui = model.ui.value
                    check(ui.failed.isEmpty()) { "PDF delivery failed: " + snapshot() }
                    ui.messages.any(::reply)
                }
            } catch (timeout: ComposeTimeoutException) {
                throw AssertionError("Missing PDF publication: " + snapshot(), timeout)
            }
            val outgoing = model.ui.value.messages.single(::reply)
            check(outgoing.sequence > incoming.sequence && outgoing.media.single() != incoming.media.single())
            if (group) {
                // The Apple sender withdraws only after decoding the reverse-color reply.
                rule.waitUntil(60000) { model.ui.value.messages.any { it.id == incoming.id && it.withdrawn } }
                waitFor(hasText("消息已撤回"))
                rule.onNodeWithContentDescription("PDF 第 2 页").assertDoesNotExist()
                rule.onNodeWithText("关闭预览").assertDoesNotExist()
                rule.onNodeWithText(title).assertDoesNotExist()
            }
            android.util.Log.i("IMAppleFixture", "$nonce $stage ${incoming.id} ${outgoing.id}")
        } finally { resolver.delete(uri, null, null) }
    }

    @Test fun exchange() = fixture { context, _, account, peer ->
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("applePeer") && android.os.Build.VERSION.SDK_INT >= 29)
        val platform = checkNotNull(args.getString("applePlatform"))
        require(platform == "Mac" || platform == "iOS")
        val nonce = checkNotNull(args.getString("applePeer"))
        require(nonce.matches(Regex("[a-f0-9]{16}")))
        val room = UUID.fromString(args.getString("swiftRoom"))
        val sender = UUID.fromString(args.getString("swiftUser"))
        val model = NativeModel(context, account)
        try {
            useAppWindow()
            rule.setContent { NativeApp(model) }
            enter("account", "android$nonce")
            enter("password", "isolated-e2e-password")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(30000) { model.ui.value.rooms.any { it.entry.room == room } }
            rule.waitUntil(20000) {
                val photo = rule.onNodeWithTag("direct-avatar-$room", useUnmergedTree = true)
                if (!photo.isDisplayed()) return@waitUntil false
                val pixels = photo.captureToImage().toPixelMap()
                val center = pixels[pixels.width / 2, pixels.height / 2]
                center.red > .9f && center.blue < .1f && center.green < .1f
            }
            tap(model.ui.value.rooms.single { it.entry.room == room }.title())
            waitFor(hasTestTag("message"))
            waitFor(hasText("$platform-$nonce"))
            val received = model.ui.value.messages.single { it.text == "$platform-$nonce" }
            check(received.sender == sender && model.ui.value.selected == room)
            val actor = checkNotNull(model.ui.value.id)
            val profiles = account.profiles(actor)
            val resources = account.resources(actor)
            suspend fun appleProfile(): ProfileResult.Visible {
                val contact = profiles.contacts(listOf(sender)).getValue(sender) as ProfileResult.Visible
                val direct = profiles.directConversations(mapOf(sender to room)).getValue(sender) as ProfileResult.Visible
                check(checkNotNull(direct.profile) == contact.profile)
                return direct
            }
            val (appleAvatar, androidAvatar) = runBlocking {
                val visible = appleProfile()
                val apple = checkNotNull(visible.profile)
                check(apple.avatar != null)
                val bytes = checkNotNull(resources.avatar(visible))
                val pixel = avatarBitmap(128) { bytes.inputStream() }.getPixel(64, 64)
                check(android.graphics.Color.red(pixel) > 220 && android.graphics.Color.green(pixel) < 30 &&
                    android.graphics.Color.blue(pixel) < 30)
                val image = android.graphics.Bitmap.createBitmap(256, 256, android.graphics.Bitmap.Config.ARGB_8888)
                image.eraseColor(android.graphics.Color.BLUE)
                val current = profiles.own()
                check(current.avatar == null)
                val blue = resources.uploadAvatar(AvatarCrop().jpeg(image))
                check(profiles.update(ProfileChange(actor.user, current.revision, avatar = AvatarChange.Set(blue))) is ProfileOutcome.Updated)
                val saved = profiles.own()
                check(saved.avatar == blue && saved.revision > current.revision)
                apple to saved
            }
            // Establish a real second device for the Apple user, then disconnect it for both withdrawals and files.
            val second = runBlocking { peer.signIn("swift$nonce", "isolated-e2e-password") }
            check(second.user == sender && second.device != UUID.fromString(args.getString("appleDevice")))
            val history = RoomHistory(context, second)
            val sync = PersonalSync(context, second)
            val before = runBlocking {
                peer.withRealtime { session ->
                    sync.synchronize(session)
                    history.synchronize(session, room)
                    history.messages(room)
                }
            }
            check(before.size == 2 && before.single { it.id == received.id } == received)
            rule.onNodeWithTag("message").performTextInput("Android-$nonce")
            rule.onNodeWithContentDescription("发送").performClick()
            rule.waitUntil(30000) { model.ui.value.messages.any { it.id == received.id && it.withdrawn } }
            waitFor(hasText("消息已撤回"))
            rule.onNodeWithText("$platform-$nonce").assertDoesNotExist()
            val reply = model.ui.value.messages.single { it.text == "Android-$nonce" }
            check(reply.sender == model.ui.value.id?.user && reply.sequence > received.sequence)
            rule.waitUntil(30000) {
                model.ui.value.rooms.any { it.entry.room == room && (it.details.peerReadThrough ?: 0) >= reply.sequence }
            }
            waitFor(hasText("· 已读", substring = true))
            rule.onNodeWithText("Android-$nonce").assert(SemanticsMatcher.expectValue(
                SemanticsProperties.StateDescription, clockTime(reply.createdAtMillis) + " · 已读"))
            rule.onNodeWithText("Android-$nonce").performTouchInput { longClick() }
            tap("撤回")
            tap("确认")
            rule.waitUntil(30000) { model.ui.value.messages.any { it.id == reply.id && it.withdrawn } }
            rule.waitUntil(45000) { model.ui.value.messages.any { it.sender == sender && it.media.isNotEmpty() } }
            val file = model.ui.value.messages.single { it.sender == sender && it.media.isNotEmpty() }
            check(file.text == "$platform file")
            runBlocking {
                val visible = appleProfile()
                val apple = checkNotNull(visible.profile)
                check(apple.avatar == null && apple.revision > appleAvatar.revision && resources.avatar(visible) == null)
                check(profiles.update(ProfileChange(actor.user, androidAvatar.revision, avatar = AvatarChange.Remove)) is ProfileOutcome.Updated)
                val cleared = profiles.own()
                check(cleared.avatar == null && cleared.revision > androidAvatar.revision)
                android.util.Log.i("IMAppleFixture", "$nonce avatars ${appleAvatar.avatar} ${appleAvatar.revision} " +
                    "${androidAvatar.avatar} ${androidAvatar.revision} ${apple.revision} ${cleared.revision}")
            }
            val output = java.io.ByteArrayOutputStream()
            runBlocking {
                account.resources(checkNotNull(model.ui.value.id)).downloadTo(room, file.id, file.media.single()) { output }
            }
            val line = "${platform}附件-$nonce"
            check(output.toByteArray().contentEquals("$line\r\n".repeat(5000).encodeToByteArray()))
            waitFor(hasText("查看文本"))
            rule.onNodeWithText("查看文本").performScrollTo().performClick()
            waitFor(hasText(line))
            rule.onAllNodesWithText(line).onFirst().assertIsDisplayed()
            tap("关闭预览")
            val resolver = context.contentResolver
            val values = android.content.ContentValues().apply {
                put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, "android-$nonce.txt")
                put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                put(android.provider.MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = checkNotNull(resolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values))
            try {
                checkNotNull(resolver.openOutputStream(uri)).use { it.write("Android附件-$nonce".repeat(5000).encodeToByteArray()) }
                rule.runOnUiThread { model.upload(room, uri) { _, _ -> } }
                rule.waitUntil(45000) { model.ui.value.messages.any { it.sender == reply.sender && it.media.isNotEmpty() } }
            } finally {
                check(resolver.delete(uri, null, null) == 1)
            }
            val androidFile = model.ui.value.messages.single { it.sender == actor.user && it.media.isNotEmpty() }
            val target = runBlocking { account.groups(actor).create(GroupCreation(actor.user, "附件互通", listOf(sender))) }
            rule.runOnUiThread { model.refreshDirectory() }
            rule.waitUntil(30000) { model.ui.value.rooms.any { it.entry.room == target && it.status is ConversationStatus.Ready } }
            rule.onNodeWithText("$platform file").performScrollTo().performTouchInput { longClick() }
            tap("复制附件")
            waitFor(hasText("复制附件到"))
            rule.onNodeWithTag("copy-target-$room").assertDoesNotExist()
            rule.onNodeWithTag("copy-target-$target").performScrollTo().performClick()
            rule.waitUntil(130000) { model.ui.value.messages.any { it.text == "$platform video" } }
            val video = model.ui.value.messages.single { it.text == "$platform video" }
            val metadata = checkNotNull(video.attachments[video.media.single()])
            check(video.sender == sender && metadata.type == "video/mp4" && metadata.durationMillis == 7000L)
            check(metadata.thumb != null)
            waitFor(hasContentDescription("视频封面"))
            rule.onNodeWithText("播放视频").performScrollTo().assertIsDisplayed().performClick()
            waitFor(hasTestTag("video-rendered"))
            waitFor(hasText("0:01 / 0:07"))
            rule.onNodeWithContentDescription("视频进度").performSemanticsAction(SemanticsActions.SetProgress) { it(4000f) }
            waitFor(hasText("0:05 / 0:07"))
            tap("关闭视频")
            fun sendVideo(asset: String, original: Boolean, after: Long): RoomMessage {
                rule.waitUntil(15000) { room !in model.ui.value.activeUploads && model.ui.value.attachment == null }
                val values = android.content.ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, "android-$nonce-$asset")
                    put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val clip = checkNotNull(resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values))
                try {
                    InstrumentationRegistry.getInstrumentation().context.assets.open(asset).use { input ->
                        checkNotNull(resolver.openOutputStream(clip)).use { input.copyTo(it) }
                    }
                    selectVideo(clip)
                    if (original) {
                        tap("发送原视频")
                        rule.onNode(hasText("发送") and hasAnyAncestor(isDialog())).performClick()
                    } else tap("压缩并发送")
                    fun matches(row: RoomMessage) = row.sender == reply.sender && row.sequence > after &&
                        row.attachments.values.singleOrNull()?.type == "video/mp4"
                    rule.waitUntil(90000) { model.ui.value.messages.any(::matches) }
                    return model.ui.value.messages.single(::matches)
                } finally {
                    check(resolver.delete(clip, null, null) == 1)
                }
            }
            val response = sendVideo("seek.mp4", true, video.sequence)
            val compressed = sendVideo("video-private.mp4", false, response.sequence)
            val compressedDuration = checkNotNull(compressed.attachments.values.single().durationMillis)
            check(compressedDuration in 1400L..1800L)
            android.util.Log.i("IMAppleFixture", "$nonce compressed ${compressed.id} $compressedDuration")
            val stickerImage = android.graphics.Bitmap.createBitmap(96, 96, android.graphics.Bitmap.Config.ARGB_8888)
            stickerImage.eraseColor(android.graphics.Color.MAGENTA)
            val png = java.io.ByteArrayOutputStream().apply {
                check(stickerImage.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, this))
            }.toByteArray()
            fun roundTripSticker(extension: String, payload: ByteArray) {
                val mime = "image/$extension"
                val digest = stickerDigest(payload)
                val imageUri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    android.content.ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, "android-$nonce.$extension")
                        put(MediaStore.MediaColumns.MIME_TYPE, mime)
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }))
                try {
                    checkNotNull(resolver.openOutputStream(imageUri)).use { it.write(payload) }
                    rule.runOnUiThread { model.addSticker(imageUri) }
                    rule.waitUntil(10000) { model.ui.value.stickers.any { it.digest == digest } }
                    rule.runOnUiThread { model.sendSticker(room, model.ui.value.stickers.single { it.digest == digest }) {} }
                } finally { resolver.delete(imageUri, null, null) }
                rule.waitUntil(90000) { model.ui.value.messages.any { row ->
                    row.sender == sender && row.attachments.values.any { it.type == mime }
                } }
                val returned = model.ui.value.messages.single { row -> row.sender == sender && row.attachments.values.any { it.type == mime } }
                check(returned.text.isEmpty())
                runBlocking {
                    check(resources.download(room, returned.id, returned.media.single()).contentEquals(payload))
                    // Apple publishes the account copy asynchronously after saving locally.
                    val remote = peer.stickers(second)
                    val synced = kotlinx.coroutines.withTimeout(15000) {
                        var items = remote.list()
                        while (items.none { it.digest == digest }) {
                            kotlinx.coroutines.delay(250)
                            items = remote.list()
                        }
                        items.single { it.digest == digest }
                    }
                    check(remote.content(synced).contentEquals(payload))
                }
            }
            roundTripSticker("png", png)
            val assets = InstrumentationRegistry.getInstrumentation().context.assets
            roundTripSticker("gif", assets.open("blink.gif").use { it.readBytes() })
            val tone = assets.open("tone.m4a").use { it.readBytes() }
            // Match the composer's recording gate before submitting after a sticker.
            rule.waitUntil(15000) { room !in model.ui.value.activeUploads && model.ui.value.attachment == null }
            val voiceJob = rule.runOnUiThread { model.upload(room, null, voice = VoiceClip(tone, 2000)) { _, _ -> } }
            // A resource request may honor up to 65 s of Retry-After before completing.
            rule.waitUntil(90000) { checkNotNull(voiceJob).isCompleted }
            rule.waitUntil(30000) {
                val state = model.ui.value
                check(state.failed.isEmpty()) { "Voice rejected: ${state.failed.first().reason}" }
                state.messages.any { row -> row.sender == actor.user &&
                    row.attachments.values.singleOrNull()?.type?.startsWith("audio/") == true }
            }
            // Apple's file importer may declare the same M4A container as audio/x-m4a.
            fun appleAudio(row: RoomMessage) = row.sender == sender &&
                row.attachments.values.singleOrNull()?.type in setOf("audio/mp4", "audio/x-m4a", "audio/m4a")
            rule.waitUntil(120000) { model.ui.value.messages.any(::appleAudio) }
            exchangePdf(model, room, sender, platform, nonce)
            val expected = model.ui.value.messages.sortedBy { it.sequence }
            val voice = expected.single(::appleAudio)
            check(voice.text.isEmpty() && voice.attachments.values.single().durationMillis in 1900L..2100L)
            check(runBlocking { resources.download(room, voice.id, voice.media.single()).contentEquals(tone) })
            check(expected.containsAll(listOf(response, compressed)))
            val duration = checkNotNull(response.attachments[response.media.single()]?.durationMillis)
            check(duration in 12000L..12050L && response.sequence > video.sequence)
            android.util.Log.i("IMAppleFixture", "$nonce video ${video.id} ${response.id} $duration")
            val originals = mapOf(
                response.id to assets.open("seek.mp4").use { it.readBytes() },
                expected.single { it.sender == actor.user && it.attachments.values.singleOrNull()?.type == "image/png" }.id to png,
                expected.single { it.sender == actor.user && it.attachments.values.singleOrNull()?.type == "image/gif" }.id to
                    assets.open("blink.gif").use { it.readBytes() },
                expected.single { it.sender == actor.user && it.attachments.values.singleOrNull()?.type?.startsWith("audio/") == true }.id to tone,
            )
            val snapshots = runBlocking {
                check(account.favorites(actor).list().items.isEmpty())
                kotlinx.coroutines.withTimeout(30000) {
                    var items = peer.favorites(second).list().items
                    while (items.size < originals.size) {
                        kotlinx.coroutines.delay(500)
                        items = peer.favorites(second).list().items
                    }
                    check(items.map { it.source.message }.toSet() == originals.keys)
                    for (item in items) {
                        val source = expected.single { it.id == item.source.message }
                        check(item.source == FavoriteSource(room, source.id, source.revision))
                        val bytes = originals.getValue(source.id)
                        val media = item.attachments.single().media
                        val resourcesForApple = peer.resources(second)
                        if (source.id == response.id || bytes === tone) {
                            resourcesForApple.playbackFavorite(item.id, media).use { stream ->
                                check(stream.size == bytes.size.toLong())
                                val tail = ByteArray(128)
                                check(stream.readAt(stream.size - tail.size, tail, 0, tail.size) == tail.size)
                                check(tail.contentEquals(bytes.copyOfRange(bytes.size - tail.size, bytes.size)))
                            }
                        }
                        val saved = java.io.ByteArrayOutputStream()
                        resourcesForApple.downloadFavoriteTo(item.id, media) { saved }
                        check(saved.toByteArray().contentEquals(bytes))
                    }
                    items
                }
            }
            check(expected.size == 16 && expected.count { it.withdrawn } == 2 && expected.count { it.media.isNotEmpty() } == 13)
            rule.onNodeWithContentDescription("返回").performClick()
            tap("附件互通")
            rule.waitUntil(30000) { model.ui.value.selected == target && model.ui.value.messages.count { it.media.isNotEmpty() } == 2 }
            val copies = model.ui.value.messages.filter { it.media.isNotEmpty() }.sortedBy { it.sequence }
            check(copies.all { it.text.isEmpty() && it.forwardedFrom == null })
            val fromAndroid = copies.single { it.sender == actor.user }
            val fromApple = copies.single { it.sender == sender }
            check((fromAndroid.media + fromApple.media + androidFile.media + file.media).distinct().size == 4)
            val copyBytes = runBlocking { resources.download(target, fromApple.id, fromApple.media.single()) }
            check(copyBytes.contentEquals("Android附件-$nonce".repeat(5000).encodeToByteArray()))
            android.util.Log.i("IMAppleFixture", "$nonce copies $target ${fromAndroid.id} ${fromApple.id}")
            rule.onNodeWithTag("message").performTextInput("Android group ready")
            rule.onNodeWithContentDescription("发送").performClick()
            exchangePdf(model, target, sender, platform, nonce, group = true)
            val groupRows = model.ui.value.messages.sortedBy { it.sequence }
            check(groupRows.size == 5 && groupRows.take(2) == copies && groupRows[2].text == "Android group ready")
            check(groupRows[3].withdrawn && groupRows[3].media.isEmpty() && groupRows[4].media.size == 1)
            rule.onNodeWithContentDescription("返回").performClick()
            tap("我的")
            tap("退出登录")
            tap("确认")
            waitFor(hasText("欢迎回来"))
            check(model.ui.value.id == null && model.ui.value.rooms.isEmpty() && model.ui.value.messages.isEmpty())
            runBlocking {
                check(history.messages(room) == before)
                peer.withRealtime { session ->
                    repeat(2) {
                        sync.synchronize(session)
                        history.synchronize(session, room, pageSize = 2)
                        check(history.messages(room).sortedBy { it.sequence } == expected)
                        history.synchronize(session, target, pageSize = 2)
                        check(history.messages(target).sortedBy { it.sequence } == groupRows)
                        check(history.coverage(target).gaps.isEmpty())
                        check(history.coverage(room).gaps.isEmpty())
                        check(sync.ownReadThrough(room) >= reply.sequence)
                        check(sync.savedMessages() == snapshots)
                    }
                }
            }
            android.util.Log.i("IMAppleFixture", "$nonce ${received.id} ${reply.id}")
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}

abstract class GatewayUiFixture : NativeUiFixture() {
    @Volatile protected var blockGateway = false
    protected val gateway = AtomicReference<Socket>()
    protected open fun trackAccountSocket(socket: Socket) {}

    override fun fixtureTls(tls: SSLSocketFactory, gatewayPort: Int): SSLSocketFactory = object : SSLSocketFactory() {
        override fun getDefaultCipherSuites() = tls.defaultCipherSuites
        override fun getSupportedCipherSuites() = tls.supportedCipherSuites
        override fun createSocket() = tls.createSocket()
        override fun createSocket(host: String, port: Int) = tls.createSocket(host, port)
        override fun createSocket(host: InetAddress, port: Int) = tls.createSocket(host, port)
        override fun createSocket(host: String, port: Int, local: InetAddress, bind: Int) =
            tls.createSocket(host, port, local, bind)
        override fun createSocket(host: InetAddress, port: Int, local: InetAddress, bind: Int) =
            tls.createSocket(host, port, local, bind)
        override fun createSocket(socket: Socket, host: String, port: Int, close: Boolean): Socket {
            if (host == "localhost" && port == gatewayPort) {
                if (blockGateway) {
                    socket.close()
                    throw java.io.IOException("Test gateway disconnected")
                }
                gateway.set(socket)
            } else if (host == "localhost") trackAccountSocket(socket)
            return tls.createSocket(socket, host, port, close)
        }
    }

}

class NativeUiTest : GatewayUiFixture() {
    private suspend fun setGroupPhoto(client: AccountClient, id: Identity, room: UUID): UUID {
        val image = android.graphics.Bitmap.createBitmap(256, 256, android.graphics.Bitmap.Config.ARGB_8888)
        val out = java.io.ByteArrayOutputStream()
        try {
            image.eraseColor(android.graphics.Color.BLUE)
            check(image.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, out))
        } finally { image.recycle() }
        val media = client.resources(id).uploadAvatar(out.toByteArray(), room = room)
        val avatars = client.groupAvatars(id)
        val revision = avatars.view(room).revision
        check(avatars.apply(AvatarCommand(room, revision, media)) is AvatarResult.Saved)
        return media
    }

    @Test fun contactLifecycle() = fixture { context, name, account, peer ->
        val login = "user_$name"
        val password = UUID.randomUUID().toString()
        val id = runBlocking { account.signIn(login, password, Registration("id$name", "联系人测试")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "小林 Alice")) }
        val api = peer.contacts(other)
        fun change(action: ContactAction) = runBlocking { api.change(api.prepare(api.state(id.user), action)) }
        fun relation() = runBlocking { api.state(id.user) }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            fun people() {
                tap("联系人")
                rule.waitUntil(20000) { model.ui.value.online }
            }
            fun lookup() {
                tap("添加好友")
                waitFor(hasTestTag("friend-id"))
                enter("friend-id", "@TO$name")
                tap("查找")
                waitFor(hasText("发送好友申请"))
            }
            fun loginAgain() {
                val before = checkNotNull(model.ui.value.id)
                tap("我的")
                rule.onNodeWithText("退出登录").performScrollTo().performClick()
                tap("确认")
                waitFor(hasText("欢迎回来"))
                enter("account", login)
                enter("password", password)
                rule.onNodeWithTag("submit").performScrollTo().performClick()
                people()
                check(model.ui.value.id?.user == id.user && model.ui.value.id?.device != before.device)
            }
            people()
            tap("添加好友")
            waitFor(hasTestTag("friend-id"))
            enter("friend-id", "id$name")
            tap("查找")
            waitFor(hasText("不能添加自己为好友"))
            rule.onNodeWithTag("friend-id").performTextReplacement("@to$name")
            tap("查找")
            waitFor(hasText("发送好友申请"))
            rule.onNodeWithText("小林 Alice").assertExists()
            check(relation().relationship == "none")
            rule.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.STARTED)
            rule.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
            rule.onNodeWithText("发送好友申请").assertDoesNotExist()
            tap("查找")
            waitFor(hasText("发送好友申请"))
            rule.onNodeWithTag("friend-id").performTextReplacement("id$name")
            rule.onNodeWithText("发送好友申请").assertDoesNotExist()
            tap("取消")
            fun findPending(label: String) {
                tap("添加好友")
                waitFor(hasTestTag("friend-id"))
                enter("friend-id", "@to$name")
                rule.onNodeWithTag("friend-id").performImeAction()
                waitFor(hasText(label))
                rule.onNodeWithText("发送好友申请").assertDoesNotExist()
            }
            lookup()
            tap("发送好友申请")
            requestCounts(0, 1)
            findPending("等待对方验证")
            tap("撤销好友申请")
            waitFor(hasText("确认"))
            tap("确认")
            requestCounts(0, 0)
            check(relation().relationship == "none")
            change(ContactAction.REQUEST)
            requestCounts(1, 0)
            findPending("对方已申请添加你为好友")
            rule.onNodeWithText("拒绝").performScrollTo().performClick()
            requestCounts(0, 0)
            check(relation().relationship == "none")
            lookup()
            tap("发送好友申请")
            requestCounts(0, 1)
            tap("新的朋友")
            waitFor(hasText("已发出的申请 · 1"))
            tap("撤销申请")
            tap("确认")
            leaveRequests()
            waitFor(hasText("暂无联系人"))
            check(relation().relationship == "none")
            lookup()
            tap("发送好友申请")
            requestCounts(0, 1)
            tap("新的朋友")
            waitFor(hasText("已发出的申请 · 1"))
            tap("撤销申请")
            change(ContactAction.ACCEPT)
            tap("确认")
            leaveRequests()
            waitFor(hasContentDescription("发消息"))
            check(relation().relationship == "accepted")
            loginAgain()
            waitFor(hasText("小林 Alice"))
            enter("contact-search", "ＡＬＩＣＥ")
            rule.onNodeWithText("小林 Alice").assertExists()
            rule.onNodeWithTag("contact-search").performTextReplacement("无此人")
            waitFor(hasText("没有匹配的联系人"))
            rule.onNodeWithTag("my-groups").assertDoesNotExist()
            rule.onNodeWithTag("contact-search").performTextReplacement("@TO$name")
            waitFor(hasText("小林 Alice"))
            rule.onNodeWithContentDescription("清除搜索").performClick()
            tap("小林 Alice")
            tap("设置备注")
            waitFor(hasTestTag("edit-value"))
            rule.onNodeWithTag("edit-value").performTextReplacement("项目同事")
            tap("保存")
            waitFor(hasText("项目同事"))
            enter("contact-search", "同事")
            rule.onNodeWithText("项目同事").assertExists()
            rule.onNodeWithContentDescription("清除搜索").performClick()
            tap("项目同事")
            tap("删除好友")
            tap("确认")
            waitFor(hasText("暂无联系人"))
            check(relation().relationship == "none")
            change(ContactAction.REQUEST)
            requestCounts(1, 0)
            loginAgain()
            requestCounts(1, 0)
            tap("新的朋友")
            tap("拒绝")
            leaveRequests()
            waitFor(hasText("暂无联系人"))
            check(relation().relationship == "none")
            change(ContactAction.REQUEST)
            acceptOnlyRequest()
            waitFor(hasContentDescription("发消息"))
            rule.waitUntil(20000) { model.ui.value.people.singleOrNull()?.display?.name != null }
            tap(checkNotNull(model.ui.value.people.single().display?.name))
            tap("加入黑名单")
            tap("确认")
            waitFor(hasText("移出黑名单"))
            check(model.ui.value.people.isEmpty())
            check(relation().let { it.relationship == "none" && !it.blocked })
            loginAgain()
            tap("移出黑名单")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.blocked.isEmpty() }
            check(model.ui.value.people.isEmpty())
            val active = checkNotNull(model.ui.value.id)
            val finalState = runBlocking { account.contacts(active).state(other.user) }
            check(!finalState.blocked && finalState.relationship == "none")
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun liveGroupAccess() = fixture { context, name, account, peer ->
        val id = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "测试成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试群主")) }
        val admin = peer.groupAdmin(owner)
        val room = runBlocking {
            val first = account.contacts(id)
            val second = peer.contacts(owner)
            first.change(first.prepare(first.state(owner.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(id.user), ContactAction.ACCEPT))
            peer.groups(owner).create(GroupCreation(owner.user, "实时权限", listOf(id.user)))
        }
        fun save(edit: GroupEdit) = runBlocking { check(admin.apply(GroupCommand(room, edit)) is GroupResult.Saved) }
        fun membership() = runBlocking { peer.withRealtime { peer.groups(owner).members(it, room).revision } }
        fun policy() = runBlocking { peer.withRealtime { it.groupPolicy(room) } }
        val original = policy()
        val base = original.permissions.getValue(MemberRole.MEMBER)
        val pin = GroupPermission.PIN_MESSAGES
        check(pin !in base)
        val text = "实时群权限测试"
        runBlocking {
            val outbox = MessageOutbox(context, owner)
            peer.withRealtime { check(outbox.deliver(it, outbox.enqueue(room, text)) is Delivery.Sent) }
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            fun menu() {
                waitFor(hasText(text))
                rule.onNodeWithText(text).performTouchInput { longClick() }
                waitFor(hasText("回复"))
            }
            val draft = "恢复权限后发送"
            waitFor(hasTestTag("message"))
            rule.onNodeWithTag("message").performTextInput(draft)
            check(GroupPermission.SEND_MESSAGES in base)
            val firstMute = System.currentTimeMillis() + 7000
            save(GroupEdit.Moderate(id.user, membership(), firstMute))
            waitFor(hasText("你已被禁言至", substring = true))
            rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(draft)
            val extension = firstMute + 5000
            save(GroupEdit.Moderate(id.user, membership(), extension))
            rule.waitUntil(10000) { model.ui.value.board.memberMuteUntilMillis > firstMute }
            val persisted = runBlocking { RoomHistory(context, id).board(room).memberMuteUntilMillis }
            check(kotlin.math.abs(persisted - extension) <= 1)
            save(GroupEdit.Policy(MemberRole.MEMBER, base - GroupPermission.SEND_MESSAGES, original.revision))
            rule.waitUntil(10000) { System.currentTimeMillis() >= firstMute + 300 }
            rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(draft)
            check(model.ui.value.board.memberMuteUntilMillis == persisted)
            waitFor(hasText("当前群角色没有发送消息权限"))
            rule.onNodeWithTag("message").assertIsNotEnabled().assertTextContains(draft)
            for (label in listOf("发送", "发送附件", "录制语音", "表情包")) {
                rule.onNodeWithContentDescription(label).assertIsNotEnabled()
            }
            save(GroupEdit.Policy(MemberRole.MEMBER, base, policy().revision))
            waitFor(hasTestTag("message") and isEnabled())
            rule.onNodeWithTag("message").assertTextContains(draft)
            rule.onNodeWithContentDescription("发送").performClick()
            rule.waitUntil(30000) { model.ui.value.messages.count { it.sender == id.user && it.text == draft } == 1 }
            menu()
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            save(GroupEdit.Policy(MemberRole.MEMBER, base + pin, policy().revision))
            waitFor(hasText("置顶消息"))
            val granted = policy()
            save(GroupEdit.Policy(MemberRole.MEMBER, base, granted.revision))
            rule.waitUntil(20000) { model.ui.value.board.policyRevision > granted.revision }
            waitFor(hasText("回复"))
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            // Revoking just the capability must also dismiss a prepared pin without a role change.
            val memberVersion = membership()
            save(GroupEdit.Policy(MemberRole.MEMBER, base + pin, policy().revision))
            tap("置顶消息")
            waitFor(hasText("置顶消息") and hasAnyAncestor(isDialog()))
            check(model.ui.value.groupConfirmation?.edit is GroupEdit.Pin)
            val beforeRevocation = policy()
            save(GroupEdit.Policy(MemberRole.MEMBER, base, beforeRevocation.revision))
            rule.waitUntil(20000) {
                val current = model.ui.value
                current.board.policyRevision > beforeRevocation.revision && current.groupConfirmation == null
            }
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            check(membership() == memberVersion && model.ui.value.board.pinned.isEmpty())
            menu()
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            val adminPolicy = policy()
            val permissions = adminPolicy.permissions.getValue(MemberRole.ADMIN)
            if (pin !in permissions) save(GroupEdit.Policy(MemberRole.ADMIN, permissions + pin, adminPolicy.revision))
            save(GroupEdit.Role(id.user, MemberRole.ADMIN, membership()))
            // The permissions RPC can see the new role before the room event arrives.
            // A subsequent membership change intentionally dismisses any open confirmation.
            val promoted = membership()
            rule.waitUntil(20000) { model.ui.value.board.membershipRevision >= promoted }
            tap("置顶消息")
            waitFor(hasText("置顶消息") and hasAnyAncestor(isDialog()))
            check(model.ui.value.groupConfirmation?.edit is GroupEdit.Pin)
            save(GroupEdit.Role(id.user, MemberRole.MEMBER, membership()))
            rule.waitUntil(20000) { model.ui.value.groupConfirmation == null }
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            check(model.ui.value.board.pinned.isEmpty())
            val invite = GroupPermission.INVITE_MEMBERS
            val initialPolicy = policy()
            check(invite !in base)
            save(GroupEdit.Policy(MemberRole.MEMBER, base + invite, initialPolicy.revision))
            // Wait for both the demotion and the subsequent invitation grant.
            val demoted = membership()
            rule.waitUntil(20000) {
                val ui = model.ui.value
                ui.groupAccess(room) != null && ui.board.membershipRevision >= demoted &&
                    ui.board.policyRevision > initialPolicy.revision
            }
            rule.onNodeWithContentDescription("群成员").performClick()
            try {
                rule.waitUntil(20000) {
                    val ui = model.ui.value
                    ui.roster?.actorRole == MemberRole.MEMBER && ui.roster.revision >= demoted &&
                        invite in ui.policy?.permissions?.get(MemberRole.MEMBER).orEmpty() &&
                        rule.onAllNodesWithTag("group-members").fetchSemanticsNodes().size == 1
                }
            } catch (failure: ComposeTimeoutException) {
                val ui = model.ui.value
                throw AssertionError("Member panel=${ui.memberPanel}, online=${ui.online}, " +
                    "selected=${ui.selected == room}, policy=${ui.board.policyRevision}, " +
                    "membership=${ui.board.membershipRevision}, roster=${ui.roster?.revision}", failure)
            }
            rule.onNodeWithTag("group-members").performScrollToNode(hasText("群邀请与审批"))
            tap("群邀请与审批")
            tap("创建邀请")
            tap("确认")
            tap("二维码")
            waitFor(hasContentDescription("群邀请二维码"))
            val previous = model.ui.value.invitations.screen as InviteScreen.Manage
            val link = previous.links.single()
            tap("撤销")
            waitFor(hasText("撤销邀请"))
            val inviteGrant = policy()
            save(GroupEdit.Policy(MemberRole.MEMBER, base, inviteGrant.revision))
            rule.waitUntil(20000) { model.ui.value.board.policyRevision > inviteGrant.revision }
            waitFor(hasText("当前账号没有邀请管理权限"))
            rule.onNodeWithContentDescription("群邀请二维码").assertDoesNotExist()
            for (label in listOf("创建邀请", "撤销邀请", "分享", "确认", "二维码", "批准"))
                rule.onNodeWithText(label).assertDoesNotExist()
            val revoked = model.ui.value.invitations.screen as InviteScreen.Manage
            check(revoked.links.isEmpty() && revoked.requests.isEmpty() && revoked.revision == null)
            val manager = peer.invitations(owner)
            check(runBlocking { manager.links(room).single().id } == link.id)
            // A third account submits while the original manager is no longer authorized.
            val args = InstrumentationRegistry.getArguments()
            val guest = AccountClient.create(context, URL("https://LOCALHOST:" + args.getString("accountPort")),
                "localhost", checkNotNull(args.getString("gatewayPort")).toInt(),
                AccountClient.realtimeSocketFactory(arrayOf(trustManager())))
            try {
                val request = runBlocking {
                    val applicant = guest.signIn("guest_$name", UUID.randomUUID().toString(), Registration("go$name", "申请人"))
                    val submit = InviteCommand(room, InviteAction.Submit(link.id, link.secret, "测试待审批申请"))
                    check(guest.invitations(applicant).apply(submit, link.secret) is InviteResult.Saved)
                    manager.requests(room).requests.single().also { check(it.applicant == applicant.user) }
                }
                save(GroupEdit.Policy(MemberRole.MEMBER, base + invite, policy().revision))
                waitFor(hasText("测试待审批申请"))
                rule.onNodeWithText("批准").performScrollTo().performClick()
                waitFor(hasText("批准申请"))
                val review = model.ui.value.invitations.screen as InviteScreen.Manage
                check(review.requests.single().id == request.id)
                save(GroupEdit.Policy(MemberRole.MEMBER, base, policy().revision))
                waitFor(hasText("当前账号没有邀请管理权限"))
                for (label in listOf("批准申请", "确认", "测试待审批申请", "拒绝", "分享"))
                    rule.onNodeWithText(label).assertDoesNotExist()
                val stale = InviteCommand(room, InviteAction.Decide(request.id, true, checkNotNull(review.revision)))
                rule.runOnUiThread { checkNotNull(model.invitations).submit(stale) }
                rule.waitForIdle()
                check(!model.ui.value.invitations.busy)
                runBlocking {
                    check(account.invitations(id).pending().isEmpty())
                    check(manager.requests(room).requests.single().id == request.id)
                    check(manager.links(room).single().remaining == 100)
                }
            } finally {
                runBlocking { guest.signOut() }
            }
            tap("关闭")
            menu()
            rule.onNodeWithText("置顶消息").assertDoesNotExist()
            val local = RoomHistory(context, id)
            val query = com.composeim.search.SearchRequest(text)
            runBlocking { check(local.withSearch { search(query) }.hits.size == 1) }
            save(GroupEdit.Moderate(id.user, membership()))
            rule.waitUntil(20000) { model.ui.value.rooms.none { it.entry.room == room } }
            rule.onNodeWithText(text).assertDoesNotExist()
            rule.onNodeWithText("回复").assertDoesNotExist()
            check(model.ui.value.messages.isEmpty() && model.ui.value.pendingGroup == null)
            runBlocking {
                val personal = PersonalSync(context, id)
                kotlinx.coroutines.withTimeout(25000) {
                    while (personal.conversationDetails()[room]?.groupRevoked != true) kotlinx.coroutines.delay(150)
                }
                check(local.messages(room).isEmpty())
                check(local.withSearch { search(query) }.hits.isEmpty())
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun groupPanelReconnect() = fixture { context, name, account, peer ->
        val id = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群管理")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "接任群主")) }
        val room = runBlocking {
            val first = account.contacts(id)
            val second = peer.contacts(other)
            first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(id.user), ContactAction.ACCEPT))
            account.groups(id).create(GroupCreation(id.user, "断线测试", listOf(other.user)))
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            waitFor(hasContentDescription("群成员"))
            fun disconnect() {
                blockGateway = true
                checkNotNull(gateway.get()).close()
                rule.waitUntil(10000) { !model.ui.value.online }
            }
            disconnect()
            rule.onNodeWithContentDescription("群成员").performClick()
            waitFor(hasText("连接恢复后将自动加载群成员"))
            blockGateway = false
            waitFor(hasText("更换群头像"))
            rule.waitUntil(10000) { model.ui.value.nickname?.room == room }
            val before = checkNotNull(model.ui.value.roster)
            check(before.actorRole == MemberRole.OWNER && before.revision == model.ui.value.policy?.membership)
            disconnect()
            waitFor(hasText("连接恢复后将自动加载群成员"))
            rule.onNodeWithText("更换群头像").assertDoesNotExist()
            check(model.ui.value.roster == null && model.ui.value.policy == null && model.ui.value.nickname == null)
            blockGateway = false
            waitFor(hasText("更换群头像"))
            check(model.ui.value.roster !== before && model.ui.value.roster == before)
            fun openTransfer() {
                rule.onNodeWithTag("group-members").performScrollToNode(hasText("转让群主"))
                tap("转让群主")
                waitFor(hasText("你将失去群主权限", substring = true))
            }
            openTransfer()
            tap("取消")
            check(model.ui.value.roster == before)
            openTransfer()
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.roster?.roles?.get(other.user) == MemberRole.OWNER }
            val updated = checkNotNull(model.ui.value.roster)
            check(updated.revision > before.revision && updated.actorRole != MemberRole.OWNER)
            check(model.ui.value.policy?.membership == updated.revision)
            rule.onNodeWithText("转让群主").assertDoesNotExist()
            disconnect()
            waitFor(hasText("连接恢复后将自动加载群成员"))
            val avatar = runBlocking {
                val current = peer.withRealtime { peer.groups(other).members(it, room) }
                check(current.actorRole == MemberRole.OWNER && current.revision == updated.revision)
                val avatar = setGroupPhoto(peer, other, room)
                val restore = GroupCommand(room, GroupEdit.Transfer(id.user, current.revision))
                check(peer.groupAdmin(other).apply(restore) is GroupResult.Saved)
                avatar
            }
            blockGateway = false
            waitFor(hasText("更换群头像"))
            val restored = checkNotNull(model.ui.value.roster)
            check(restored.actorRole == MemberRole.OWNER && restored.revision > updated.revision)
            check(model.ui.value.policy?.membership == restored.revision)
            waitFor(hasText("移除"))
            check(runBlocking { account.groupAvatars(id).view(room).media } == avatar)
            tap("移除")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.avatarVersion > 0 }
            waitFor(hasText("更换群头像"))
            rule.onNodeWithText("移除").assertDoesNotExist()
            check(runBlocking { peer.groupAvatars(other).view(room).media } == null)
            disconnect()
            waitFor(hasText("连接恢复后将自动加载群成员"))
            tap("关闭")
            blockGateway = false
            rule.waitUntil(20000) { model.ui.value.online }
            rule.onNodeWithText("更换群头像").assertDoesNotExist()
            check(model.ui.value.roster == null)
            rule.onNodeWithContentDescription("群成员").performClick()
            openTransfer()
            runBlocking {
                val leave = GroupCommand(room, GroupEdit.Membership(other.user, restored.revision, false))
                check(peer.groupAdmin(other).apply(leave) is GroupResult.Saved)
            }
            rule.waitUntil(20000) { model.ui.value.roster?.roles?.keys == setOf(id.user) }
            waitFor(hasText("群成员（1）"))
            rule.onNodeWithText("你将失去群主权限", substring = true).assertDoesNotExist()
            check(checkNotNull(model.ui.value.roster).revision > restored.revision)
        } finally {
            blockGateway = false
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun confirmedRevocationResumesOnStartup() = fixture { context, name, account, peer ->
        val login = "user_$name"
        val password = UUID.randomUUID().toString()
        val id = runBlocking {
            val identity = account.signIn(login, password, Registration("id$name", "恢复设备操作"))
            val target = peer.signIn(login, password)
            val devices = account.devices(identity)
            devices.enqueue(devices.prepare(target.device))
            check(devices.pending() != null && devices.list().size == 2)
            identity
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) {
                val ui = model.ui.value
                ui.online && !ui.devicesBusy && ui.devices.singleOrNull()?.current == true
            }
            runBlocking {
                check(account.devices(id).pending() == null)
                check(account.devices(id).list().single().device == id.device)
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun remoteDeviceSignOut() = fixture { context, name, account, peer ->
        val login = "user_$name"
        val password = UUID.randomUUID().toString()
        val id = runBlocking { account.signIn(login, password, Registration("id$name", "设备测试")) }
        val other = runBlocking { peer.signIn(login, password) }
        val model = NativeModel(context, account, background = true)
        val additional = mutableListOf<AccountClient>()
        try {
            rule.setContent { NativeApp(model) }
            tap("我的")
            tap("登录设备")
            waitFor(hasText("当前设备"))
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.devices.size == 2 }
            check(model.ui.value.devices.single { !it.current }.device == other.device)
            tap("退出")
            tap("取消")
            check(runBlocking { account.devices(id).list().size } == 2)
            tap("退出")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.devices.singleOrNull()?.current == true }
            rule.onNodeWithText("退出").assertDoesNotExist()
            val renewed = runBlocking {
                check(runCatching { peer.devices(other).list() }.isFailure)
                check(peer.restore() == null)
                peer.signIn(login, password)
            }
            check(renewed.user == id.user && renewed.device != other.device)
            tap("刷新设备列表")
            waitFor(hasText("退出"))
            check(DeliveryJobs.schedule(context, id))
            runBlocking {
                val devices = peer.devices(renewed)
                check(devices.revoke(devices.prepare(id.device)))
            }
            rule.waitUntil(45000) { model.ui.value.id == null }
            waitFor(hasText("欢迎回来"))
            check(runBlocking { account.restore() } == null)
            check(context.getSystemService(android.app.job.JobScheduler::class.java).getPendingJob(DeliveryJobs.ID) == null)
            val state = model.ui.value
            check(!state.online && state.devices.isEmpty() && state.rooms.isEmpty() && state.messages.isEmpty() && state.profile == null)
            enter("account", login)
            enter("password", password)
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(20000) { model.ui.value.online }
            val active = checkNotNull(model.ui.value.id)
            check(active.user == id.user && active.device != id.device)
            check(runBlocking { account.devices(active).list().map { it.device }.toSet() } == setOf(active.device, renewed.device))
            val args = InstrumentationRegistry.getArguments()
            val tls = AccountClient.realtimeSocketFactory(arrayOf(trustManager()))
            // URL spelling separates the test credential stores on the same loopback service.
            fun extra(suffix: String) = AccountClient.create(context,
                URL("https://LOCALHOST:" + args.getString("accountPort") + suffix), "localhost",
                checkNotNull(args.getString("gatewayPort")).toInt(), tls).also { additional.add(it) }
            runBlocking { extra("").signIn(login, password) }
            tap("我的")
            tap("登录设备")
            tap("退出所有其他设备")
            waitFor(hasText("确认退出以下 2 台设备", substring = true))
            runBlocking { extra("/").signIn(login, password) }
            tap("确认")
            rule.waitUntil(20000) { !model.ui.value.devicesBusy && model.ui.value.devices.size == 4 }
            check(runBlocking { account.devices(active).list().size } == 4)
            tap("退出所有其他设备")
            waitFor(hasText("确认退出以下 3 台设备", substring = true))
            tap("确认")
            rule.waitUntil(20000) { !model.ui.value.devicesBusy && model.ui.value.devices.singleOrNull()?.current == true }
            rule.onNodeWithText("退出所有其他设备").assertDoesNotExist()
            check(runBlocking { account.devices(active).list().single().device } == active.device)
            check(model.ui.value.pendingRevocation == null)
            // Force both remote sessions to observe the revocation before reusing their stores.
            runBlocking {
                for (client in additional) {
                    val identity = checkNotNull(client.identity.value)
                    check(runCatching { client.devices(identity).list() }.isFailure)
                    check(client.restore() == null)
                }
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking {
                for (client in additional) client.signOut()
                account.signOut()
            }
        }
    }

    @Test fun recoveryAndPasswordChange() = fixture { context, name, account, _ ->
        val handle = "user_$name"
        val old = UUID.randomUUID().toString()
        val reset = UUID.randomUUID().toString()
        val replacement = UUID.randomUUID().toString()
        val secret = AccountClient.recoveryCode()
        val id = runBlocking {
            val identity = account.signIn(handle, old, Registration("id$name", "恢复测试"))
            account.enableRecoveryCode(identity, handle, old, secret)
            account.signOut()
            identity
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            tap("通过恢复码找回账号")
            enter("security-account", handle)
            enter("security-code", secret)
            enter("security-next", reset)
            rule.onNodeWithText("重置密码").assertIsNotEnabled()
            enter("security-confirm", reset)
            tap("重置密码")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.security == null }
            enter("account", handle)
            enter("password", reset)
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            tap("我的")
            check(account.identity.value?.user == id.user)
            tap("账号安全")
            tap("设置离线恢复码")
            tap("生成恢复码")
            rule.onNodeWithText("启用恢复码").assertIsNotEnabled()
            tap("修改登录密码")
            enter("security-account", handle)
            enter("security-current", reset)
            enter("security-next", replacement)
            enter("security-confirm", replacement)
            tap("更新密码")
            tap("确认")
            waitFor(hasText("欢迎回来"))
            check(account.identity.value == null)
            check(runBlocking { account.signIn(handle, replacement).user } == id.user)
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun invitationDuringSignInAndCancellation() = fixture { context, name, account, peer ->
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "小林")) }
        val manager = peer.invitations(owner)
        val room = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "邀请测试群", emptyList())) }
        val secret = runBlocking {
            check(manager.apply(InviteCommand(room, InviteAction.Create(manager.revision(room)))) is InviteResult.Saved)
            manager.links(room).single().secret
        }
        val qr = invitationQr(secret)
        val pixels = IntArray(qr.width * qr.height)
        qr.getPixels(pixels, 0, qr.width, 0, 0, qr.width, qr.height)
        val source = com.google.zxing.RGBLuminanceSource(qr.width, qr.height, pixels)
        val binary = com.google.zxing.BinaryBitmap(com.google.zxing.common.HybridBinarizer(source))
        check(com.google.zxing.qrcode.QRCodeReader().decode(binary).text == secret.shareUrl())
        val model = NativeModel(context, account)
        try {
            rule.runOnUiThread { model.invitationLink(secret.shareUrl()) }
            rule.setContent { NativeApp(model) }
            tap("注册")
            enter("account", "user_$name")
            enter("password", UUID.randomUUID().toString())
            enter("handle", "id$name")
            enter("name", "测试用户")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            waitFor(hasText("邀请测试群"))
            rule.onNodeWithTag("join-note").performTextInput("请加入")
            tap("申请加入")
            tap("确认")
            waitFor(hasText("等待管理员审批"))
            check(runBlocking { manager.requests(room).requests.single().note } == "请加入")
            tap("关闭")
            tap("联系人")
            tap("通过邀请加入群聊")
            rule.onNodeWithTag("invite-input").performTextInput(secret.shareUrl())
            tap("预览邀请")
            tap("撤销申请")
            tap("确认")
            rule.waitUntil(20000) { !model.ui.value.invitations.busy && model.ui.value.invitations.message == "已撤销入群申请" }
            check(runBlocking { manager.requests(room).requests.isEmpty() })
            tap("关闭")
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun registerAcceptSendSearchLogout() = fixture { context, name, account, peer ->
        val model = NativeModel(context, account)
        try {
            useAppWindow()
            rule.setContent { NativeApp(model) }
            tap("注册")
            enter("account", "user_$name")
            enter("password", UUID.randomUUID().toString())
            enter("handle", "id$name")
            enter("name", "测试用户")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            tap("联系人")
            runBlocking {
                val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "小林"))
                val api = peer.contacts(other)
                api.change(api.prepare(api.state(checkNotNull(account.identity.value).user), ContactAction.REQUEST))
            }
            acceptOnlyRequest()
            waitFor(hasContentDescription("发消息"))
            rule.onNodeWithContentDescription("发消息").performClick()
            waitFor(hasTestTag("message"))
            tap("Aa")
            tap("粗体")
            rule.onNodeWithTag("message").performTextInput("Android 你好")
            rule.onNodeWithContentDescription("发送").performClick()
            waitFor(hasText("Android 你好") and !hasTestTag("message"))
            rule.onNodeWithContentDescription("返回").performClick()
            tap("消息")
            waitFor(hasContentDescription("搜索"))
            rule.onNodeWithContentDescription("搜索").performClick()
            waitFor(hasTestTag("query"))
            rule.onNodeWithTag("query").performTextInput("你好")
            tap("Android 你好")
            waitFor(hasTestTag("message"))
            val bubble = hasText("Android 你好") and hasClickAction() and !hasTestTag("message")
            waitFor(bubble)
            rule.onNode(bubble).performTouchInput { longClick() }
            tap("收藏")
            waitFor(hasText("已收藏"))
            rule.onNodeWithTag("message").performTextInput("多选第二条")
            rule.onNodeWithTag("message").performTextInputSelection(androidx.compose.ui.text.TextRange(2, 4))
            tap("Aa")
            tap("斜体")
            rule.onNodeWithContentDescription("发送").performClick()
            rule.waitUntil(20000) { model.ui.value.messages.size == 2 }
            val snapshot = model.ui.value
            val second = snapshot.messages.single { it.text == "多选第二条" }
            check(second.spans == listOf(TextSpan(2, 2, TextStyleKind.ITALIC)))
            rule.onNodeWithText("多选第二条").performTouchInput { longClick() }
            tap("多选")
            waitFor(hasText("已选 1/100"))
            rule.onNodeWithTag("source-${snapshot.messages.single { it.id != second.id }.id}").performClick()
            waitFor(hasText("已选 2/100"))
            tap("转发")
            waitFor(hasTestTag("target-${snapshot.selected}"))
            rule.onNodeWithTag("forward-submit").assertIsNotEnabled()
            rule.onNodeWithTag("target-${snapshot.selected}").performClick()
            rule.onNodeWithTag("forward-submit").assertIsEnabled().performClick()
            rule.waitUntil(30000) { model.ui.value.messages.size == 4 && model.ui.value.forwards.isEmpty() }
            check(model.ui.value.messages.sortedBy { it.sequence }.map { it.text } ==
                listOf("Android 你好", "多选第二条", "Android 你好", "多选第二条"))
            val ordered = model.ui.value.messages.sortedBy { it.sequence }
            check(ordered.take(2).all { it.forwardedFrom == null })
            check(ordered.takeLast(2).map { it.forwardedFrom } == ordered.take(2).map { ForwardedFrom(it.id, it.sender) })
            waitFor(hasText("转发的消息"))
            val forwarded = ordered.last()
            val metadata = "转发的消息 · " + clockTime(forwarded.createdAtMillis)
            waitFor(hasText(forwarded.text) and SemanticsMatcher("forwarded message metadata") {
                it.config.getOrNull(SemanticsProperties.StateDescription)?.startsWith(metadata) == true
            })
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasTestTag("query"))
            rule.onNodeWithContentDescription("返回").performClick()
            tap("联系人")
            tap("  发起群聊")
            rule.onNodeWithTag("group-name").performTextInput("管理测试")
            val friend = "group-${checkNotNull(peer.identity.value).user}"
            waitFor(hasTestTag(friend))
            rule.onNodeWithTag(friend).performClick()
            tap("创建")
            rule.waitUntil(10000) { model.ui.value.selected != null }
            rule.waitUntil(10000) { model.ui.value.let { state -> state.rooms.any { it.entry.room == state.selected } } }
            waitFor(hasContentDescription("群成员"))
            val currentRoom = checkNotNull(model.ui.value.selected)
            val actor = checkNotNull(account.identity.value)
            val avatars = account.groupAvatars(actor)
            runBlocking { setGroupPhoto(account, actor, currentRoom) }
            rule.onNodeWithContentDescription("群成员").performClick()
            tap("移除")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.avatarVersion > 0 }
            check(runBlocking { avatars.view(currentRoom).media } == null)
            rule.waitUntil(20000) { model.ui.value.nickname?.room == currentRoom }
            tap("我的群昵称")
            waitFor(hasTestTag("edit-value"))
            rule.onNodeWithTag("edit-value").performTextInput("本群小林")
            tap("保存")
            rule.waitUntil(20000) { model.ui.value.nickname?.name == "本群小林" }
            check(runBlocking { account.nicknames(actor).read(currentRoom).name } == "本群小林")
            tap("编辑公告")
            rule.onNodeWithTag("edit-value").performTextInput("本周安排")
            tap("保存")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.board.body == "本周安排" && model.ui.value.pendingGroup == null }
            tap("关闭")
            waitFor(hasText("公告 · 本周安排"))
            rule.onNodeWithTag("message").performTextInput("群聊置顶测试")
            rule.onNodeWithContentDescription("发送").performClick()
            waitFor(hasText("群聊置顶测试") and !hasTestTag("message"))
            rule.onNodeWithText("群聊置顶测试").performTouchInput { longClick() }
            tap("置顶消息")
            waitFor(hasText("置顶消息") and hasAnyAncestor(isDialog()))
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.board.pinned.size == 1 }
            rule.onNodeWithContentDescription("群成员").performClick()
            tap("置顶 · 群聊置顶测试")
            rule.onNodeWithContentDescription("群成员").performClick()
            waitFor(hasTestTag("group-members"))
            rule.onNodeWithTag("group-members").performScrollToNode(hasText("群邀请与审批"))
            tap("群邀请与审批")
            tap("创建邀请")
            tap("确认")
            tap("二维码")
            waitFor(hasContentDescription("群邀请二维码"))
            tap("收起")
            val group = checkNotNull(model.ui.value.selected)
            val other = checkNotNull(peer.identity.value)
            val participant = peer.invitations(other)
            val manager = account.invitations(checkNotNull(account.identity.value))
            runBlocking {
                val revision = manager.revision(group)
                check(peer.groupAdmin(other).apply(GroupCommand(group, GroupEdit.Membership(other.user, revision, false))) is GroupResult.Saved)
                val link = manager.links(group).single()
                val command = InviteCommand(group, InviteAction.Submit(link.id, link.secret, "重新入群"))
                check(participant.apply(command, link.secret) is InviteResult.Saved)
            }
            tap("刷新")
            waitFor(hasText("重新入群"))
            rule.onNodeWithText("批准").performScrollTo().performClick()
            tap("确认")
            rule.waitUntil(20000) {
                val snapshot = model.ui.value
                val state = snapshot.invitations
                val panel = state.screen as? InviteScreen.Manage ?: return@waitUntil false
                !state.busy && state.message == "已处理入群申请" && panel.requests.isEmpty() &&
                    panel.links.singleOrNull()?.remaining == 99 && panel.access == snapshot.groupAccess(group) &&
                    panel.revision == panel.access?.membership
            }
            val panel = model.ui.value.invitations.screen as InviteScreen.Manage
            check(runBlocking { manager.revision(group) == panel.revision && manager.links(group).single().remaining == 99 })
            rule.onNodeWithText("撤销").performScrollTo().assertIsEnabled().performClick()
            tap("确认")
            waitFor(hasText("邀请已撤销"))
            tap("关闭")
            val target = runBlocking {
                val names = peer.nicknames(other)
                names.update(NicknameChange(names.read(group), "青松组员"))
                val outbox = MessageOutbox(context, other)
                peer.withRealtime { outbox.deliver(it, outbox.enqueue(group, "群消息管理测试")) as Delivery.Sent }
            }
            waitFor(hasText("群消息管理测试"))
            waitFor(hasText("青松组员"))
            rule.onNodeWithText("群消息管理测试").performTouchInput { longClick() }
            tap("移除群消息")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.messages.any { it.id == target.message && it.withdrawn } }
            rule.onNodeWithContentDescription("返回").performClick()
            tap("我的")
            tap("收藏")
            waitFor(hasText("Android 你好"))
            rule.onNodeWithContentDescription("取消收藏").performClick()
            tap("确认")
            waitFor(hasText("暂无收藏"))
            rule.onNodeWithContentDescription("返回").performClick()
            tap("登录设备")
            waitFor(hasText("当前设备"))
            rule.onNodeWithContentDescription("返回").performClick()
            tap("退出登录")
            tap("确认")
            waitFor(hasText("欢迎回来"))
            check(account.identity.value == null)
        } finally {
            model.viewModelScope.cancel()
            if (account.identity.value != null) runBlocking { account.signOut() }
        }
    }
}
