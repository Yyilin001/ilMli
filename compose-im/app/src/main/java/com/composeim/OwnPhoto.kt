package com.composeim

import android.graphics.Bitmap
import androidx.compose.runtime.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.*

@Composable
internal fun ownPhoto(state: ClientState, model: NativeModel): Bitmap? {
    val id = state.id ?: return null
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    return key(id, state.online, state.profile?.avatar) {
        produceState<Bitmap?>(null, lifecycle) {
            if (!state.online) return@produceState
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                try {
                    while (isActive) {
                        val display = try { model.ownPresentation(id) }
                            catch (cancelled: CancellationException) { throw cancelled }
                            catch (_: Exception) { null }
                        if (display == null) {
                            delay(10_000)
                            continue
                        }
                        val photo = try { model.avatar(display) }
                            catch (cancelled: CancellationException) { throw cancelled }
                            catch (_: Exception) { null }
                        val remaining = display.remainingMillis
                        if (remaining > 0) {
                            value = photo
                            delay(remaining)
                            value = null
                        }
                        if (remaining < 500) delay(500)
                    }
                } finally { value = null }
            }
        }.value
    }
}
