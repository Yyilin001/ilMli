package com.composeim

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch

// Linked by LiveKitNegotiation only for PeerConnectionTransport.negotiate.
// Coalesce pending requests, never cancel an offer between setLocalDescription and send.
// The transport still owns cancellation when the room is closed.
@OptIn(FlowPreview::class)
internal fun <T> queueOffers(waitMs: Long, scope: CoroutineScope, negotiate: suspend (T) -> Unit): (T) -> Unit {
    val pending = Channel<T>(Channel.CONFLATED)
    val job = scope.launch {
        pending.receiveAsFlow().debounce(waitMs).collect { negotiate(it) }
    }
    job.invokeOnCompletion { pending.cancel() }
    return { pending.trySend(it) }
}
