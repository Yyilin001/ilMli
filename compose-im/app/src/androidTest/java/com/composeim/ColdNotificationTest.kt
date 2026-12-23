package com.composeim

import android.app.Application
import android.os.Build
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class ColdNotificationTest {
    @Test fun prepare() {
        val nonce = InstrumentationRegistry.getArguments().getString("coldAlert")
        assumeTrue(nonce != null)
        require(checkNotNull(nonce).matches(Regex("[a-f0-9]{16}")))
        check(BuildConfig.DEBUG && BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.applicationContext as Application
        if (Build.VERSION.SDK_INT >= 33) {
            instrumentation.uiAutomation.grantRuntimePermission(app.packageName, android.Manifest.permission.POST_NOTIFICATIONS)
        }
        val client = checkNotNull(configuredClient(app))
        val owner = runBlocking { client.signIn("android$nonce", "isolated-e2e-password") }
        val alerts = MessageAlerts(app, owner)
        alerts.enabled = true
        check(alerts.enabled)
        // The runner exits immediately. Wait for the same preference file to flush before process death.
        check(app.getSharedPreferences("alerts-${owner.user}-${owner.device}", 0).edit().commit())
    }
}
