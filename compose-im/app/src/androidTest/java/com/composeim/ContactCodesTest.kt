package com.composeim

import android.app.Activity
import android.app.Instrumentation
import android.content.ContentValues
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.provider.MediaStore
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class ContactCodesTest : NativeUiFixture() {
    @Test fun cardAndPhotoLookup() = fixture { context, name, account, peer ->
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val resolver = context.contentResolver
        val me = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "名片测试")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "名片好友")) }
        val model = NativeModel(context, account)
        fun scan(value: String, expected: String) {
            val image = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, "card-$name.png")
                put(MediaStore.MediaColumns.MIME_TYPE, "image/png")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }))
            try {
                checkNotNull(resolver.openOutputStream(image)).use { check(qrBitmap(value).compress(Bitmap.CompressFormat.PNG, 100, it)) }
                val pick = PickVisualMedia().createIntent(context, PickVisualMediaRequest(PickVisualMedia.ImageOnly))
                val filter = IntentFilter(pick.action).apply {
                    pick.categories?.forEach { addCategory(it) }
                    pick.type?.let { addDataType(it) }
                }
                val result = Instrumentation.ActivityResult(Activity.RESULT_OK, Intent().setData(image))
                val monitor = instrumentation.addMonitor(filter, result, true)
                try {
                    rule.onNodeWithText("从相册识别二维码").performScrollTo().performClick()
                    check(monitor.hits == 1)
                    waitFor(hasText(expected))
                } finally { instrumentation.removeMonitor(monitor) }
            } finally { resolver.delete(image, null, null) }
        }
        try {
            withMainActivity(context, model) { scenario ->
                tap("联系人")
                tap("添加好友")
                waitFor(hasText("我的名片二维码"))
                rule.onNodeWithText("我的名片二维码").performScrollTo().performClick()
                waitFor(hasContentDescription("好友名片二维码"))
                val bitmap = rule.onNodeWithContentDescription("好友名片二维码").captureToImage().asAndroidBitmap()
                check(readQr(bitmap.copy(Bitmap.Config.ARGB_8888, false)) == "iim://add-friend?handle=id$name")
                tap("复制公开 ID")
                waitFor(hasText("已复制公开 ID"))
                scenario.onActivity {
                    val clipboard = it.getSystemService(android.content.ClipboardManager::class.java)
                    check(clipboard.primaryClip?.getItemAt(0)?.text?.toString() == "@id$name")
                }
                tap("关闭")
                scan("https://example.invalid/?handle=to$name", "未识别到好友名片或群邀请")
                rule.onNodeWithText("发送好友申请").assertDoesNotExist()
                scan("iim://add-friend?handle=to$name", "发送好友申请")
                rule.onNodeWithTag("friend-id").assertTextContains("@to$name")
                rule.onNodeWithText("名片好友").assertExists()
                check(runBlocking { peer.contacts(other).state(me.user).relationship == "none" })
                rule.onNodeWithContentDescription("清除输入").performClick()
                rule.onNodeWithText("发送好友申请").assertDoesNotExist()
                val link = runBlocking {
                    val room = peer.groups(other).create(GroupCreation(other.user, "名片入口邀请", emptyList()))
                    val api = peer.invitations(other)
                    check(api.apply(InviteCommand(room, InviteAction.Create(api.revision(room)))) is InviteResult.Saved)
                    api.links(room).single().secret
                }
                scan(link.shareUrl(), "名片入口邀请")
                waitFor(hasText("申请加入"))
                check(runBlocking { account.invitations(me).preview(link).let { !it.member && it.request == null } })
            }
        } finally { runBlocking { account.signOut() } }
    }
}
