package com.composeim

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels

class MainActivity : ComponentActivity() {
    private val model by viewModels<NativeModel>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        else window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        enableEdgeToEdge()
        route(intent)
        setContent {
            NativeApp(model)
        }
    }

    // Older launchers can capture Overview before onPause. Protect the window as
    // soon as it loses focus, while allowing screenshots in the active foreground.
    private var resumed = false

    private fun updateLegacyCapture(hasFocus: Boolean = hasWindowFocus()) {
        if (Build.VERSION.SDK_INT >= 33) return
        if (resumed && hasFocus) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        updateLegacyCapture(hasFocus)
    }

    override fun onPause() {
        resumed = false
        updateLegacyCapture()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        updateLegacyCapture()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        route(intent)
    }

    private fun route(intent: Intent) {
        model.notification(intent.getStringExtra("openAlert"))
        if (intent.action == Intent.ACTION_VIEW) {
            val link = intent.dataString
            intent.data = null
            if (link != null) model.openLink(link)
        }
    }
}
