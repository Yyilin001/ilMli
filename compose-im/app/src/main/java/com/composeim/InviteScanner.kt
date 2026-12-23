package com.composeim

import android.Manifest
import android.content.pm.PackageManager
import android.os.SystemClock
import android.util.Size
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.*
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.composeim.client.InviteSecret
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.util.concurrent.Executors

// Use only the Y plane. CameraX may pad the end of each row and omit the last row's padding.
internal class InviteDecoder {
    private val reader = QRCodeReader()
    private var pixels = ByteArray(0)

    fun read(width: Int, height: Int, rowStride: Int, buffer: java.nio.ByteBuffer): String? {
        if (pixels.size != width * height) pixels = ByteArray(width * height)
        val input = buffer.duplicate()
        val start = input.position()
        for (row in 0 until height) {
            input.position(start + row * rowStride)
            input.get(pixels, row * width, width)
        }
        val source = PlanarYUVLuminanceSource(pixels, width, height, 0, 0, width, height, false)
        return try {
            reader.decode(BinaryBitmap(HybridBinarizer(source)), mapOf(DecodeHintType.TRY_HARDER to true)).text
        } catch (_: ReaderException) {
            null
        } finally {
            reader.reset()
        }
    }
}

@Composable
internal fun ScanInvitation(enabled: Boolean, open: (InviteSecret) -> Unit) {
    ScanCode(enabled, "群邀请", "粘贴邀请链接") { value ->
        val secret = try { InviteSecret.parse(value) } catch (_: IllegalArgumentException) { return@ScanCode false }
        open(secret)
        true
    }
}

@Composable
internal fun ScanCode(enabled: Boolean, kind: String, alternative: String, accept: (String) -> Boolean) {
    val context = LocalContext.current
    fun granted() = context.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
    var scanning by rememberSaveable { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
        if (allowed && enabled) scanning = true
        else if (!allowed) error = "未获相机权限，可在系统设置中允许访问，或$alternative"
    }
    TextButton({
        error = null
        if (granted()) scanning = true else permission.launch(Manifest.permission.CAMERA)
    }, enabled = enabled) { Text("扫描二维码") }
    error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
    if (scanning && enabled && granted()) {
        var invalid by remember { mutableStateOf(false) }
        AlertDialog(onDismissRequest = { scanning = false }, title = { Text("扫描$kind") }, text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                CameraPreview(onFailure = {
                    scanning = false
                    error = "相机暂时不可用，请重试或$alternative"
                }) { value ->
                    if (!scanning) return@CameraPreview
                    if (accept(value)) scanning = false else invalid = true
                }
                Text(if (invalid) "未识别为$kind，请更换二维码" else "将${kind}二维码对准相机")
            }
        }, confirmButton = { TextButton({ scanning = false }) { Text("取消扫描") } })
    }
}

@Composable
private fun CameraPreview(onFailure: () -> Unit, onCode: (String) -> Unit) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val previewView = remember(context) { PreviewView(context).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FIT_CENTER
    } }
    val receive by rememberUpdatedState(onCode)
    AndroidView({ previewView }, Modifier.fillMaxWidth().aspectRatio(1f))
    LifecycleResumeEffect(previewView, owner) {
        val main = ContextCompat.getMainExecutor(context)
        val worker = Executors.newSingleThreadExecutor()
        val preview = Preview.Builder().build().apply { setSurfaceProvider(previewView.surfaceProvider) }
        val analysis = ImageAnalysis.Builder().setResolutionSelector(ResolutionSelector.Builder()
            .setResolutionStrategy(ResolutionStrategy(Size(1280, 960), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER))
            .build()).setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
        val decoder = InviteDecoder()
        var nextFrame = 0L
        var active = true
        var provider: ProcessCameraProvider? = null
        var camera: Camera? = null
        val stateObserver = androidx.lifecycle.Observer<CameraState> { state ->
            if (active && state.error != null) onFailure()
        }
        analysis.setAnalyzer(worker) { image ->
            image.use {
                val now = SystemClock.elapsedRealtime()
                if (now < nextFrame) return@setAnalyzer
                nextFrame = now + 150
                val plane = image.planes[0]
                val text = decoder.read(image.width, image.height, plane.rowStride, plane.buffer) ?: return@setAnalyzer
                main.execute {
                    if (active && owner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) receive(text)
                }
            }
        }
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (!active) return@addListener
            try {
                val cameras = future.get()
                provider = cameras
                val selector = if (cameras.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA))
                    CameraSelector.DEFAULT_BACK_CAMERA else CameraSelector.DEFAULT_FRONT_CAMERA
                camera = cameras.bindToLifecycle(owner, selector, preview, analysis)
                camera?.cameraInfo?.cameraState?.observe(owner, stateObserver)
            } catch (_: Exception) {
                onFailure()
            }
        }, main)
        onPauseOrDispose {
            active = false
            camera?.cameraInfo?.cameraState?.removeObserver(stateObserver)
            analysis.clearAnalyzer()
            provider?.unbind(preview, analysis)
            worker.shutdown()
        }
    }
}
