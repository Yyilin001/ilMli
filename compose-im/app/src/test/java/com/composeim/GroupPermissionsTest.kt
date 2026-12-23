package com.composeim

import com.composeim.client.GroupPermission
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException

class GroupPermissionsTest {
    private val pin = setOf(GroupPermission.PIN_MESSAGES)

    @Test fun retriesInconsistentReadsButStopsAtExplicitDenial() = runTest {
        var calls = 0
        val granted = resolveGroupPermissions({ true }) {
            when (++calls) {
                1 -> throw IOException()
                2 -> null
                else -> pin
            }
        }
        assertEquals(pin, granted)
        assertEquals(3, calls)
        val denied = resolveGroupPermissions({ true }) {
            if (++calls == 4) emptySet() else pin
        }
        assertTrue(denied.isEmpty())
        assertEquals(4, calls)
    }

    @Test fun dropsLateGrantAndDoesNotRetryAfterAccessChanges() = runTest {
        var current = true
        var calls = 0
        val result = resolveGroupPermissions({ current }) {
            calls++
            current = false
            pin
        }
        assertTrue(result.isEmpty())
        assertEquals(1, calls)
        assertTrue(resolveGroupPermissions({ current }) {
            calls++
            pin
        }.isEmpty())
        assertEquals(1, calls)
    }

    @Test fun unavailableReadsAreBoundedAndCancellationPropagates() = runTest {
        var attempts = 0
        assertTrue(resolveGroupPermissions({ true }) {
            attempts++
            null
        }.isEmpty())
        assertEquals(3, attempts)
        try {
            resolveGroupPermissions({ true }) { throw CancellationException() }
            fail("Cancelled permission request returned a result")
        } catch (_: CancellationException) {}
    }
}
