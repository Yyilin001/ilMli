package com.composeim

import android.app.Application
import android.graphics.Bitmap
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.io.File
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class ScanFixtureTest {
    @Test fun prepare() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("scanFixture") == "true")
        check(BuildConfig.DEBUG && BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        val app = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as Application
        val client = checkNotNull(configuredClient(app))
        val nonce = UUID.randomUUID().toString().replace("-", "").take(12)
        runBlocking {
            val owner = client.signIn("peer_$nonce", UUID.randomUUID().toString(), Registration("to$nonce", "群主"))
            val api = client.invitations(owner)
            for (index in 1..2) {
                val room = client.groups(owner).create(GroupCreation(owner.user, "扫码测试群$index", emptyList()))
                check(api.apply(InviteCommand(room, InviteAction.Create(api.revision(room)))) is InviteResult.Saved)
                val qr = invitationQr(api.links(room).single().secret)
                File(app.cacheDir, "invite$index.png").outputStream().use {
                    check(qr.compress(Bitmap.CompressFormat.PNG, 100, it))
                }
            }
            File(app.cacheDir, "invite3.png").outputStream().use {
                check(qrBitmap(contactLink("to$nonce")).compress(Bitmap.CompressFormat.PNG, 100, it))
            }
            client.signOut()
            client.signIn("user_$nonce", UUID.randomUUID().toString(), Registration("id$nonce", "申请人"))
        }
    }
}
