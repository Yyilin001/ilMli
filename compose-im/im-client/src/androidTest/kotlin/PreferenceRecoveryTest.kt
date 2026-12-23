package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class PreferenceRecoveryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val baseline = PreferenceSnapshot(owner.user, 4, PrivacySetting.ReadReceipts(true, true))
    private val command = PreferenceChange(baseline, PrivacySetting.ReadReceipts(false, true))
    private fun store() = PersonalSync(context, owner)
    private fun api(send: (JSONObject) -> JSONObject) = Preferences(owner, store()) { _, body -> send(checkNotNull(body)) }
    private fun applied(request: JSONObject): JSONObject {
        val result = JSONObject().put("value", command.setting.json()).put("revision", 5)
        val receipt = request.put("outcome", JSONObject().put("applied", result)).put("resolvedAtMilliseconds", 100)
        return JSONObject().put("receipt", JSONObject().put("_0", receipt))
    }

    @Test fun pendingRestrictionsAreLocalAndCommandsCannotBeReplaced() = runBlocking {
        store().rememberPreference(baseline)
        val first = api { throw IOException() }
        assertTrue(runCatching { first.update(command) }.exceptionOrNull() is IOException)
        assertEquals(command, store().pendingPreferences().single().change)
        assertFalse(store().allowsReadReceipt(ConversationKind.DIRECT))
        assertTrue(store().allowsReadReceipt(ConversationKind.GROUP))
        assertEquals(baseline, store().preferences().single())
        assertTrue(runCatching { first.enqueue(command.copy(operation = UUID.randomUUID())) }.exceptionOrNull() is PreferenceInProgress)
        val activity = PreferenceSnapshot(owner.user, 1, PrivacySetting.LiveActivity(false, true))
        store().rememberPreference(activity)
        first.enqueue(PreferenceChange(activity, PrivacySetting.LiveActivity(true, false)))
        assertEquals(PrivacySetting.LiveActivity(false, false), store().activityPolicy())
        assertEquals(2, first.pending().size)
        assertTrue(PersonalSync(context, owner.copy(device = UUID.randomUUID())).pendingPreferences().isEmpty())
        assertTrue(PersonalSync(context, owner.copy(user = UUID.randomUUID())).pendingPreferences().isEmpty())
    }

    @Test fun malformedReceiptAndConflictDoNotSettleUnknownOperation() = runBlocking {
        val invalid = api { body ->
            body.getJSONObject("fingerprint").put("digest", "wrong")
            applied(body)
        }
        invalid.enqueue(command)
        assertTrue(runCatching { invalid.resume(command) }.exceptionOrNull() is InvalidFrame)
        val fractional = api { body ->
            applied(body).also {
                it.getJSONObject("receipt").getJSONObject("_0").getJSONObject("outcome")
                    .getJSONObject("applied").put("revision", 5.5)
            }
        }
        assertTrue(runCatching { fractional.resume(command) }.exceptionOrNull() is InvalidFrame)
        val conflict = api { JSONObject().put("fingerprintConflict", JSONObject()) }
        assertTrue(runCatching { conflict.resume(command) }.exceptionOrNull() is PreferenceRejected)
        assertEquals(command, store().pendingPreferences().single().change)
        assertTrue(store().preferences().isEmpty())
        val newer = baseline.copy(revision = 6)
        store().rememberPreference(newer)
        assertEquals(5L, api(::applied).resume(command).revision)
        assertEquals(newer, store().preferences().single())
        assertTrue(store().pendingPreferences().isEmpty())
    }

    @Test fun cooldownSurvivesReopenAndHonorsServerHint() = runBlocking {
        val deferred = api { body ->
            val hint = body.put("reason", "rateLimited").put("retryAfterMilliseconds", 60000)
            JSONObject().put("deferred", JSONObject().put("_0", hint))
        }
        deferred.enqueue(command)
        val failure = runCatching { deferred.resume(command) }.exceptionOrNull() as PreferenceDeferred
        val reopened = api { error("Unexpected request during cooldown") }
        assertEquals(failure.retryAtMillis, reopened.pending().single().retryAtMillis)
        assertTrue(runCatching { reopened.resume(command) }.exceptionOrNull() is PreferenceDeferred)
        assertTrue(runCatching { reopened.update(command) }.exceptionOrNull() is PreferenceDeferred)
    }

    @Test fun commitFailureKeepsTheOriginalOperation() = runBlocking {
        store().rememberPreference(baseline)
        val client = api(::applied)
        client.enqueue(command)
        val file = context.noBackupFilesDir.resolve("personal-${owner.user}-${owner.device}.sqlite")
        fun sql(command: String) = android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use { it.execSQL(command) }
        sql("""CREATE TRIGGER interrupt_setting BEFORE INSERT ON preference_cache
            BEGIN SELECT RAISE(ABORT,'interrupt setting'); END""")
        val error = runCatching { client.resume(command) }.exceptionOrNull()
        assertTrue(error is android.database.sqlite.SQLiteException && error.message.orEmpty().contains("interrupt setting"))
        sql("DROP TRIGGER interrupt_setting")
        assertEquals(command, store().pendingPreferences().single().change)
        assertEquals(baseline, store().preferences().single())
        assertEquals(command.setting, api(::applied).resume(command).setting)
        assertTrue(store().pendingPreferences().isEmpty())
    }
}
