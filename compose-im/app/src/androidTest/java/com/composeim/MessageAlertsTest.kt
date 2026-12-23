package com.composeim

import android.Manifest
import android.app.Application
import android.app.NotificationManager
import android.os.Build
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.*
import org.junit.Test

class MessageAlertsTest {
    @Test fun privateNotificationRequiresMatchingAccountAndSingleUseToken() = runBlocking {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext.applicationContext as Application
        if (Build.VERSION.SDK_INT >= 33) {
            instrumentation.uiAutomation.grantRuntimePermission(app.packageName, Manifest.permission.POST_NOTIFICATIONS)
        }
        val manager = app.getSystemService(NotificationManager::class.java)
        val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
        val room = UUID.randomUUID()
        val alerts = MessageAlerts(app, owner)
        val peer = UUID.randomUUID()
        val entry = DirectoryEntry(room, ConversationKind.DIRECT, 1, 1)
        fun inbox(seq: Long): Inbox {
            val preview = ConversationPreview(UUID.randomUUID(), peer, seq, 1, "private body", 0, seq)
            val status = ConversationStatus.Ready(seq, 0, 0, 0, 1, preview)
            return Inbox(true, listOf(Conversation(entry, status, ConversationDetails(name = "private name"))))
        }
        try {
            alerts.enabled = true
            alerts.update(inbox(1))
            alerts.foreground = false
            alerts.update(inbox(2))
            val notification = withTimeout(5000) {
                while (manager.activeNotifications.none { it.id == 1 }) delay(50)
                manager.activeNotifications.first { it.id == 1 }.notification
            }
            assertNotNull(notification.contentIntent)
            assertFalse(notification.extras.toString().contains("private"))
            val key = "alerts-${owner.user}-${owner.device}"
            val token = checkNotNull(app.getSharedPreferences(key, 0).getString("room/$room", null)).substringAfter('/')
            val other = MessageAlerts(app, Identity(UUID.randomUUID(), UUID.randomUUID()))
            assertNull(other.consume(token))
            assertNull(alerts.consume("invalid"))
            alerts.update(inbox(3))
            val replacement = checkNotNull(app.getSharedPreferences(key, 0).getString("room/$room", null)).substringAfter('/')
            assertNotEquals(token, replacement)
            assertNull(alerts.consume(token))
            withTimeout(5000) {
                while (manager.activeNotifications.none {
                    it.id == 1 && it.notification.contentIntent != notification.contentIntent
                }) delay(50)
            }
            val another = UUID.randomUUID()
            val old = inbox(3).rooms.single()
            val second = old.copy(entry = entry.copy(room = another))
            alerts.update(Inbox(true, listOf(old, second)))
            val otherToken = checkNotNull(app.getSharedPreferences(key, 0).getString("room/$another", null)).substringAfter('/')
            withTimeout(5000) {
                while (manager.activeNotifications.count { it.id == 1 } != 2) delay(50)
            }
            assertNotEquals(replacement, otherToken)
            assertEquals(room, MessageAlerts(app, owner).consume(replacement))
            assertEquals(another, alerts.target(otherToken))
            alerts.update(Inbox(true, listOf(old, second.copy(status = ConversationStatus.Retry(1)))))
            assertEquals(another, alerts.target(otherToken))
            alerts.update(Inbox(true, listOf(old, second.copy(status = ConversationStatus.Unavailable))))
            assertNull(alerts.consume(otherToken))
            assertNull(alerts.consume(replacement))
            withTimeout(5000) { while (manager.activeNotifications.any { it.id == 1 }) delay(50) }
            val next = inbox(4).rooms.single()
            alerts.update(Inbox(true, listOf(next, next.copy(entry = second.entry))))
            withTimeout(5000) { while (manager.activeNotifications.count { it.id == 1 } != 2) delay(50) }
            val prefs = app.getSharedPreferences(key, 0)
            val tokens = listOf(room, another).map { checkNotNull(prefs.getString("room/$it", null)).substringAfter('/') }
            alerts.enabled = false
            withTimeout(5000) { while (manager.activeNotifications.any { it.id == 1 }) delay(50) }
            alerts.enabled = true
            tokens.forEach { assertNull(alerts.consume(it)) }
            // An upgrade must still be able to route the single alert from the previous format.
            prefs.edit().putString("open", "legacy/$room").apply()
            assertEquals(room, alerts.consume("legacy"))
            assertNull(alerts.consume("legacy"))
        } finally { alerts.enabled = false }
    }
}
