package com.composeim.client

import kotlinx.coroutines.*
import org.junit.Test

class ResourceRequestTest {
    @Test fun onlyExplicitlyDelayedRefusalsRetry() = runBlocking {
        for (failure in listOf(AccountFailure(429, null, null), AccountFailure(429, 66, null),
            AccountFailure(503, 1, null), java.io.IOException())) {
            var count = 0
            val error = runCatching { resourceRequest<Unit> { count++; throw failure } }.exceptionOrNull()
            check(error === failure && count == 1)
        }
        var count = 0
        val start = android.os.SystemClock.elapsedRealtime()
        val result = resourceRequest { if (++count == 1) throw AccountFailure(429, 1, null) else "ok" }
        check(result == "ok" && count == 2 && android.os.SystemClock.elapsedRealtime() - start >= 1000)
        count = 0
        val pending = launch(start = CoroutineStart.UNDISPATCHED) {
            resourceRequest<Unit> { count++; throw AccountFailure(429, 60, null) }
        }
        pending.cancelAndJoin()
        check(count == 1)
    }
}
