package com.stskcxfz.flutterim

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
  private var callChannel: IMCallPlatformChannel? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    callChannel = IMCallPlatformChannel(
      activity = this,
      messenger = flutterEngine.dartExecutor.binaryMessenger,
    )
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<out String>,
    grantResults: IntArray,
  ) {
    if (callChannel?.onRequestPermissionsResult(requestCode, grantResults) == true) {
      return
    }
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
  }

  override fun onDestroy() {
    callChannel?.dispose()
    callChannel = null
    super.onDestroy()
  }
}
