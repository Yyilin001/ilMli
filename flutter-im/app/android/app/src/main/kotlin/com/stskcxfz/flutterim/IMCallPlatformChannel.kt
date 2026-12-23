package com.stskcxfz.flutterim

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * First-party Android call, permission & audio-focus bridge matching iOS
 * `IMCallPlatformChannel` (`com.stskcxfz.im/call`).
 */
class IMCallPlatformChannel(
  private val activity: Activity,
  messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

  companion object {
    const val CHANNEL_NAME = "com.stskcxfz.im/call"
    const val PERMISSION_REQUEST_CODE = 40912
  }

  private val context: Context = activity.applicationContext
  private val channel = MethodChannel(messenger, CHANNEL_NAME)
  private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
  private val mainHandler = Handler(Looper.getMainLooper())
  private var focusRequest: AudioFocusRequest? = null
  private var previousAudioMode: Int = AudioManager.MODE_NORMAL
  private var audioActivated: Boolean = false
  private var pendingPermissionResult: MethodChannel.Result? = null

  private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
    when (focusChange) {
      AudioManager.AUDIOFOCUS_LOSS,
      AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
        if (audioActivated) {
          audioActivated = false
          mainHandler.post { channel.invokeMethod("onAudioSessionDeactivated", null) }
        }
      }
      AudioManager.AUDIOFOCUS_GAIN -> {
        audioActivated = true
        mainHandler.post { channel.invokeMethod("onAudioSessionActivated", null) }
      }
    }
  }

  init {
    channel.setMethodCallHandler(this)
  }

  fun onRequestPermissionsResult(
    requestCode: Int,
    grantResults: IntArray,
  ): Boolean {
    if (requestCode != PERMISSION_REQUEST_CODE) return false
    val pending = pendingPermissionResult ?: return true
    pendingPermissionResult = null
    val allGranted = grantResults.isNotEmpty() &&
      grantResults.all { it == PackageManager.PERMISSION_GRANTED }
    pending.success(allGranted)
    return true
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "ensureCallPermissions" -> {
        val isVideo = call.argument<Boolean>("isVideo") ?: false
        val required = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (isVideo) {
          required.add(Manifest.permission.CAMERA)
        }
        val missing = required.filter {
          ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
          result.success(true)
        } else {
          pendingPermissionResult?.success(false)
          pendingPermissionResult = result
          ActivityCompat.requestPermissions(
            activity,
            missing.toTypedArray(),
            PERMISSION_REQUEST_CODE,
          )
        }
      }
      "reportIncomingCall" -> {
        result.success(null)
      }
      "reportIncomingCallAnswered" -> {
        val isVideo = call.argument<Boolean>("isVideo") ?: false
        requestCommunicationAudioFocus(speakerOn = isVideo)
        result.success(null)
      }
      "reportOutgoingCallStarted" -> {
        val isVideo = call.argument<Boolean>("isVideo") ?: false
        requestCommunicationAudioFocus(speakerOn = isVideo)
        result.success(null)
      }
      "reportCallConnected" -> {
        val speakerOn = call.argument<Boolean>("speakerOn") ?: false
        requestCommunicationAudioFocus(speakerOn = speakerOn)
        result.success(null)
      }
      "reportCallEnded" -> {
        abandonCommunicationAudioFocus()
        result.success(null)
      }
      "setSpeakerphoneOn" -> {
        val enabled = call.argument<Boolean>("enabled") ?: false
        @Suppress("DEPRECATION")
        audioManager.isSpeakerphoneOn = enabled
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  private fun requestCommunicationAudioFocus(speakerOn: Boolean) {
    if (!audioActivated) {
      previousAudioMode = audioManager.mode
    }
    audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
    @Suppress("DEPRECATION")
    audioManager.isSpeakerphoneOn = speakerOn

    val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val attrs = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
      val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        .setAudioAttributes(attrs)
        .setOnAudioFocusChangeListener(focusChangeListener)
        .build()
      focusRequest = request
      audioManager.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    } else {
      @Suppress("DEPRECATION")
      audioManager.requestAudioFocus(
        focusChangeListener,
        AudioManager.STREAM_VOICE_CALL,
        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
      ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    // Always notify Dart on focus grant (even if already activated) so incoming
    // accept or consecutive calls never get stuck waiting for audio activation.
    if (granted) {
      audioActivated = true
      mainHandler.post { channel.invokeMethod("onAudioSessionActivated", null) }
    }
  }

  private fun abandonCommunicationAudioFocus() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
      focusRequest = null
    } else {
      @Suppress("DEPRECATION")
      audioManager.abandonAudioFocus(focusChangeListener)
    }
    @Suppress("DEPRECATION")
    audioManager.isSpeakerphoneOn = false
    audioManager.mode = previousAudioMode
    if (audioActivated) {
      audioActivated = false
      mainHandler.post { channel.invokeMethod("onAudioSessionDeactivated", null) }
    }
  }

  fun dispose() {
    pendingPermissionResult?.success(false)
    pendingPermissionResult = null
    abandonCommunicationAudioFocus()
    channel.setMethodCallHandler(null)
  }
}
