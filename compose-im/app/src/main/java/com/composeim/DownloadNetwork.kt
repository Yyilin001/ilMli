package com.composeim

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.horizontalScroll
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal data class DownloadPolicy(val cellular: Boolean = true, val constrained: Boolean = true,
    val automatic: Set<FileCategory> = emptySet(), val limitMiB: Int = 10) {
    fun admits(type: FileCategory, bytes: Long) =
        type != FileCategory.ALL && type in automatic && bytes in 1..limitMiB * 1_048_576L

    fun permits(onCellular: Boolean, dataSaver: Boolean) =
        (cellular || !onCellular) && (constrained || !dataSaver)
}

internal class DownloadRestricted : java.io.IOException("Download restricted by network settings")

internal class DownloadNetwork(private val context: Context, id: Identity) {
    private val preferences by lazy {
        context.getSharedPreferences("download-${id.user}-${id.device}", Context.MODE_PRIVATE)
    }

    suspend fun read() = withContext(Dispatchers.IO) {
        DownloadPolicy(preferences.getBoolean("cellular", true), preferences.getBoolean("constrained", true),
            FileCategory.entries.filter { it.name in preferences.getStringSet("automatic", emptySet()).orEmpty() }.toSet(),
            preferences.getInt("limit", 10))
    }

    suspend fun save(value: DownloadPolicy) = withContext(Dispatchers.IO) {
        preferences.edit().putBoolean("cellular", value.cellular)
            .putBoolean("constrained", value.constrained)
            .putStringSet("automatic", value.automatic.map { it.name }.toSet())
            .putInt("limit", value.limitMiB).commit()
    }

    private fun settings() = callbackFlow {
        val listener = android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, _ -> trySend(Unit) }
        preferences.registerOnSharedPreferenceChangeListener(listener)
        trySend(Unit)
        awaitClose { preferences.unregisterOnSharedPreferenceChangeListener(listener) }
    }.map { read() }.distinctUntilChanged()

    private fun eligible(): Boolean {
        val manager = context.getSystemService(ConnectivityManager::class.java) ?: return false
        val caps = manager.getNetworkCapabilities(manager.activeNetwork) ?: return false
        return !caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    private fun eligibleNetwork() = callbackFlow {
        val manager = checkNotNull(context.getSystemService(ConnectivityManager::class.java))
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: android.net.Network, caps: NetworkCapabilities) {
                trySend(eligible())
            }
            override fun onLost(network: android.net.Network) { trySend(eligible()) }
        }
        manager.registerDefaultNetworkCallback(callback)
        trySend(eligible())
        awaitClose { manager.unregisterNetworkCallback(callback) }
    }.distinctUntilChanged()

    private suspend fun candidates(history: RoomHistory, library: StickerShelf, policy: DownloadPolicy): Flow<ChatFile> {
        val usage = library.storage(history)
        val budget = (usage.quota.bytes - usage.shelf.cached).coerceAtLeast(0)
        return history.automaticCandidates(budget) { policy.admits(it.kind.category, it.size) }
    }

    // The current directory and successful publications are the durable work list.
    // Check both preferences and the actual transport again after JobScheduler wakes us.
    suspend fun batch(history: RoomHistory, resources: Resources, library: StickerShelf,
        policy: DownloadPolicy): Boolean = withContext(Dispatchers.IO) {
        if (policy.automatic.isEmpty()) return@withContext false
        if (!eligible() || preferences.getLong("retryAt", 0) > System.currentTimeMillis()) return@withContext true
        var completed = 0
        val remaining = candidates(history, library, policy).firstOrNull { entry ->
            if (completed == 2 || !eligible() || read() != policy) return@firstOrNull true
            try {
                history.cacheOriginal(entry, resources)
                library.storage(history)
                completed++
            } catch (failure: AccountFailure) {
                if (failure.status !in setOf(403, 404, 410)) {
                    val retry = (failure.retryAfterSeconds ?: 5L).coerceIn(1, 86400)
                    check(preferences.edit().putLong("retryAt", System.currentTimeMillis() + retry * 1000).commit())
                    throw failure
                }
            }
            false
        }
        remaining != null
    }

    suspend fun prefetch(feed: MessagingClient, resources: Resources, library: StickerShelf,
        schedule: (Boolean) -> Unit) = withContext(Dispatchers.IO) {
        settings().collectLatest { policy ->
            if (policy.automatic.isEmpty()) {
                schedule(false)
                return@collectLatest
            }
            combine(eligibleNetwork(), feed.state.map { it.online }.distinctUntilChanged()) { eligible, online ->
                eligible && online
            }.distinctUntilChanged().collectLatest { enabled ->
                val history = feed.history
                history.downloadChanges.collect {
                    delay(500)
                    val generation = history.downloadChanges.value
                    try {
                        val needed = candidates(history, library, policy).firstOrNull() != null
                        schedule(needed)
                        if (!needed || !enabled) return@collect
                        var backoff = 5_000L
                        while (history.downloadChanges.value == generation) {
                            val wait = preferences.getLong("retryAt", 0) - System.currentTimeMillis()
                            if (wait > 0) delay(wait.coerceAtMost(86_400_000L))
                            try {
                                if (!batch(history, resources, library, policy)) {
                                    schedule(false)
                                    break
                                }
                                backoff = 5_000L
                                delay(500)
                            } catch (cancel: CancellationException) { throw cancel }
                            catch (_: Exception) {
                                delay(backoff)
                                backoff = minOf(300_000L, backoff * 2)
                            }
                        }
                    } catch (cancel: CancellationException) { throw cancel }
                    catch (_: Exception) { schedule(true) }
                }
            }
        }
    }

    suspend fun checkRequest() {
        val policy = read()
        if (policy.cellular && policy.constrained) return
        val manager = context.getSystemService(ConnectivityManager::class.java) ?: throw DownloadRestricted()
        val capabilities = manager.getNetworkCapabilities(manager.activeNetwork) ?: throw DownloadRestricted()
        val cellular = capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)
        val constrained = !capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) &&
            manager.restrictBackgroundStatus != ConnectivityManager.RESTRICT_BACKGROUND_STATUS_DISABLED
        if (!policy.permits(cellular, constrained)) throw DownloadRestricted()
    }
}

@Composable
internal fun NetworkSettings(id: Identity) {
    val context = LocalContext.current.applicationContext
    val settings = remember(id) { DownloadNetwork(context, id) }
    var policy by remember(id) { mutableStateOf<DownloadPolicy?>(null) }
    var pending by remember(id) { mutableStateOf<DownloadPolicy?>(null) }
    var failed by remember(id) { mutableStateOf(false) }
    LaunchedEffect(settings, pending) {
        val update = pending
        if (update == null) policy = settings.read()
        else {
            failed = !settings.save(update)
            pending = null
        }
    }
    val palette = currentImPalette()
    Column(
        Modifier
            .fillMaxSize()
            .background(palette.groupedCanvas)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val value = policy
        if (value == null) LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink)
        else {
            ImSectionHeader("手动下载权限")
            ImGroupedCard {
                DownloadSwitch("允许蜂窝网络下载", value.cellular, pending == null) { pending = value.copy(cellular = it) }
                HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                DownloadSwitch("允许省流量模式下载", value.constrained, pending == null) { pending = value.copy(constrained = it) }
            }
            ImSectionFooter("适用于聊天和收藏中手动下载的原件及重试。省流量模式限制仅在按流量计费的网络上生效。已经开始的任务会继续。")
            ImSectionHeader("自动下载原件")
            ImGroupedCard {
                val categories = libraryCategories.entries.filter { it.key != FileCategory.ALL }
                categories.forEachIndexed { idx, (category, label) ->
                    DownloadSwitch(label, category in value.automatic, pending == null) { enabled ->
                        pending = value.copy(automatic = if (enabled) value.automatic + category else value.automatic - category)
                    }
                    if (idx < categories.lastIndex) {
                        HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                }
            }
            ImGroupedCard {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("单个原件上限", style = MaterialTheme.typography.titleSmall, color = palette.ink)
                    Row(Modifier.horizontalScroll(rememberScrollState())) {
                        for (size in listOf(1, 5, 10, 20, 50)) FilterChip(
                            selected = value.limitMiB == size,
                            onClick = { pending = value.copy(limitMiB = size) },
                            label = { Text("$size MiB") },
                            modifier = Modifier.padding(end = 6.dp),
                            enabled = pending == null && value.automatic.isNotEmpty(),
                        )
                    }
                }
            }
            ImSectionFooter("仅在非蜂窝且不按流量计费的网络上，按从新到旧的顺序自动缓存符合条件的聊天原件。可在管理存储空间中调整缓存上限。")
            if (failed) Text("设置未能写入本机，请重试", Modifier.padding(horizontal = 4.dp), color = palette.dangerTint, style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
private fun DownloadSwitch(label: String, value: Boolean, enabled: Boolean, change: (Boolean) -> Unit) {
    val palette = currentImPalette()
    ListItem(
        headlineContent = { Text(label, color = palette.ink) },
        modifier = Modifier.toggleable(value = value, enabled = enabled, role = Role.Switch, onValueChange = change),
        trailingContent = { Switch(value, onCheckedChange = null, enabled = enabled) },
        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
    )
}
