package com.composeim

import android.app.*
import android.content.Context
import android.content.Intent
import com.composeim.client.*
import java.util.UUID
import androidx.core.content.edit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal class AlertIndex(private val owner: Identity) {
    private val latest = mutableMapOf<UUID, Long>()
    private var initialized = false

    fun advance(inbox: Inbox, foreground: Boolean, now: Long): Set<UUID> {
        if (!inbox.online) return emptySet()
        val result = mutableSetOf<UUID>()
        for ((entry, status, details) in inbox.rooms) {
            val ready = status as? ConversationStatus.Ready ?: continue
            val previous = latest[entry.room] ?: 0
            latest[entry.room] = maxOf(previous, ready.head)
            val preview = ready.preview ?: continue
            if (initialized && !foreground && !details.archived && details.muteUntilMillis <= now &&
                ready.unreadCount > 0 && preview.sender != owner.user && preview.sequence > maxOf(previous, ready.readThrough))
                result.add(entry.room)
        }
        initialized = true
        return result
    }
}

internal class MessageAlerts(private val app: Application, private val owner: Identity) {
    private val manager = app.getSystemService(NotificationManager::class.java)
    private val settings = app.getSharedPreferences("alerts-${owner.user}-${owner.device}", Context.MODE_PRIVATE)
    private val index = AlertIndex(owner)
    private val channel = "messages"
    var foreground = true
    private val allowed: Boolean
        get() = manager.areNotificationsEnabled() &&
            manager.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE
    var remoteEnabled: Boolean
        get() = settings.getBoolean("remote", false) && allowed
        set(value) { settings.edit { putBoolean("remote", value) } }
    var enabled: Boolean
        get() = settings.getBoolean("enabled", false) && allowed
        set(value) {
            settings.edit { putBoolean("enabled", value) }
            if (!value) clear()
        }

    // Notification tags are visible to the system. Keep them separate from both
    // room IDs and the one-use capabilities carried inside immutable PendingIntents.
    private data class Route(val room: UUID, val tag: String?, val token: String) {
        val key get() = if (tag == null) "open" else "room/$room"
    }

    private fun routes(): List<Route> = settings.all.mapNotNull { (key, value) ->
        if (value !is String) return@mapNotNull null
        val fields = value.split('/')
        if (fields.size != 2) return@mapNotNull null
        runCatching {
            when {
                key == "open" -> Route(UUID.fromString(fields.last()), null, fields.first())
                key.startsWith("room/") -> Route(UUID.fromString(key.substringAfter('/')), fields.first(), fields.last())
                else -> null
            }
        }.getOrNull()
    }

    private fun revoke(route: Route) {
        settings.edit { remove(route.key) }
        manager.cancel(route.tag, 1)
    }

    fun clear() = routes().forEach(::revoke)

    fun target(token: String): UUID? = routes().singleOrNull { it.token == token }?.room

    fun consume(token: String): UUID? {
        val route = routes().singleOrNull { it.token == token } ?: return null
        revoke(route)
        return route.room.takeIf { enabled }
    }

    suspend fun update(inbox: Inbox) {
        val rooms = index.advance(inbox, foreground, System.currentTimeMillis())
        if (!enabled) {
            clear()
            return
        }
        if (!inbox.online) return
        val existing = routes().associateBy { it.room }
        if (rooms.isEmpty() && existing.isEmpty()) return
        val rows = inbox.rooms.associateBy { it.entry.room }
        for ((room, route) in existing) {
            val row = rows[room]
            if (row == null || row.status == ConversationStatus.Unavailable || row.details.archived ||
                row.details.muteUntilMillis > System.currentTimeMillis() ||
                (row.status as? ConversationStatus.Ready)?.unreadCount == 0) revoke(route)
        }
        if (rooms.isEmpty()) return
        manager.createNotificationChannel(NotificationChannel(channel, "新消息", NotificationManager.IMPORTANCE_DEFAULT))
        val pending = rooms.map { room ->
            val previous = existing[room]
            if (previous != null && previous.tag == null) revoke(previous)
            Route(room, previous?.tag ?: UUID.randomUUID().toString(), UUID.randomUUID().toString())
        }
        // Publish all tokens to the in-process store before suspending. A concurrent opt-out
        // or logout can then invalidate them even if this collector is cancelled during I/O.
        settings.edit {
            for (route in pending) putString(route.key, "${route.tag}/${route.token}")
        }
        // A synchronous edit waits for outstanding apply() writes to this file. Never expose
        // a notification before a newly launched process can read its route.
        val saved = withContext(Dispatchers.IO) { settings.edit().commit() }
        for (route in pending) {
            if (settings.getString(route.key, null) != "${route.tag}/${route.token}") continue
            if (!saved || foreground || !enabled) {
                revoke(route)
                continue
            }
            val tag = route.tag
            val token = route.token
            val intent = Intent(app, MainActivity::class.java).setAction("com.composeim.OPEN.$tag")
                .putExtra("openAlert", token)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val open = PendingIntent.getActivity(app, 1, intent,
                PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT)
            val alert = Notification.Builder(app, channel).setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle("收到新消息").setContentText("点按查看会话").setContentIntent(open)
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).build()
            try { manager.notify(tag, 1, alert) } catch (_: SecurityException) { revoke(route) }
        }
    }
}
