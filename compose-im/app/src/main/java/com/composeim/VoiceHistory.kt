package com.composeim

import android.content.Context
import androidx.core.content.edit
import com.composeim.client.Identity
import kotlinx.collections.immutable.toPersistentSet
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.util.UUID

/** Heard state belongs to this installation. It does not advance chat read receipts. */
internal class VoiceHistory(private val app: Context, private val owner: Identity) {
    private val lock = Mutex()
    private val heard = linkedSetOf<UUID>()
    private val storage by lazy { app.getSharedPreferences("heard-${owner.user}-${owner.device}", Context.MODE_PRIVATE) }
    private var loaded = false

    suspend fun snapshot(played: UUID? = null) = withContext(Dispatchers.IO) {
        lock.withLock {
            if (!loaded) {
                storage.getString("messages", null)?.split(',')?.mapNotNullTo(heard) {
                    runCatching { UUID.fromString(it) }.getOrNull()
                }
                loaded = true
            }
            if (played != null && heard.add(played)) {
                while (heard.size > 1000) heard.remove(heard.first())
                storage.edit { putString("messages", heard.joinToString(",")) }
            }
            heard.toPersistentSet()
        }
    }
}
