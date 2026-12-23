package com.composeim

import com.composeim.client.AccountFailure
import com.composeim.client.ProfileResult
import com.composeim.client.Profiles
import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.flow

// Retry transient failures once after serving the other batches. Denials are final.
internal fun contactBatches(
    targets: Collection<UUID>,
    lookup: suspend (Collection<UUID>) -> Map<UUID, ProfileResult>,
) = flow {
    var pending = targets.distinct()
    repeat(2) { attempt ->
        val retry = mutableListOf<UUID>()
        for (batch in pending.chunked(Profiles.BATCH_SIZE)) {
            currentCoroutineContext().ensureActive()
            val results = try {
                lookup(batch)
            } catch (error: InvalidFrame) {
                throw error
            } catch (error: AccountFailure) {
                if (error.status !in 500..599 || error.retryAfterSeconds != null) throw error
                null
            } catch (_: IOException) {
                null
            } ?: batch.associateWith { ProfileResult.Retry }
            emit(results)
            retry.addAll(results.filterValues { it == ProfileResult.Retry }.keys)
        }
        if (attempt == 0 && retry.isNotEmpty()) {
            delay(1000)
            pending = retry
        } else return@flow
    }
}
