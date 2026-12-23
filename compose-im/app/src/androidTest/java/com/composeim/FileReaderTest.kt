package com.composeim

import android.app.Application
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test

class FileReaderTest {
    @Test fun login() {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.getString("filePhase") == "login")
        check(BuildConfig.LOCAL_JOB_CA.isNotEmpty())
        val context = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as Application
        val account = checkNotNull(configuredClient(context))
        runBlocking { account.signIn("read_" + checkNotNull(args.getString("fixture")), "isolated-e2e-password") }
    }
}
