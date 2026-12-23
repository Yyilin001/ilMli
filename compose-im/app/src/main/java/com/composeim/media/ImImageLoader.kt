package com.composeim.media

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import coil3.ImageLoader
import coil3.asImage
import coil3.decode.DataSource
import coil3.fetch.FetchResult
import coil3.fetch.Fetcher
import coil3.fetch.ImageFetchResult
import coil3.gif.AnimatedImageDecoder
import coil3.gif.GifDecoder
import coil3.key.Keyer
import coil3.memory.MemoryCache
import coil3.request.CachePolicy
import coil3.request.ImageRequest
import coil3.request.Options
import coil3.request.SuccessResult
import coil3.toBitmap
import com.composeim.NativeModel
import com.composeim.client.GroupAvatarView
import com.composeim.client.ProfileResult
import com.composeim.client.Sticker
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * 强类型 IM 图片请求契约：
 * 所有请求键均显式包含 `accountId` 与业务 revision/mediaId，
 * 既确保多账号切换零串图，也让头像更新后即时失效旧图。
 */
internal sealed interface ImImageRequest {
    val accountId: UUID
    val cacheKey: String

    data class UserAvatar(
        override val accountId: UUID,
        val userId: UUID,
        val mediaId: UUID,
        val revision: Long,
        val display: ProfileResult.Visible,
    ) : ImImageRequest {
        override val cacheKey: String = ImImageKeys.userAvatar(accountId, userId, mediaId, revision)
    }

    data class GroupAvatar(
        override val accountId: UUID,
        val roomId: UUID,
        val mediaId: UUID,
        val revision: Long,
        val view: GroupAvatarView,
    ) : ImImageRequest {
        override val cacheKey: String = ImImageKeys.groupAvatar(accountId, roomId, mediaId, revision)
    }

    data class MessageThumbnail(
        override val accountId: UUID,
        val roomId: UUID,
        val messageId: UUID,
        val mediaId: UUID,
        val large: Boolean = false,
    ) : ImImageRequest {
        override val cacheKey: String = ImImageKeys.messageThumbnail(accountId, roomId, messageId, mediaId, large)
    }

    data class StickerStill(
        override val accountId: UUID,
        val sticker: Sticker,
    ) : ImImageRequest {
        override val cacheKey: String = ImImageKeys.stickerStill(accountId, sticker.id, sticker.type)
    }
}

internal object ImImageKeys {
    fun userAvatar(accountId: UUID, userId: UUID, mediaId: UUID, revision: Long): String =
        "im:user-avatar:$accountId:$userId:$mediaId:$revision"

    fun groupAvatar(accountId: UUID, roomId: UUID, mediaId: UUID, revision: Long): String =
        "im:group-avatar:$accountId:$roomId:$mediaId:$revision"

    fun messageThumbnail(accountId: UUID, roomId: UUID, messageId: UUID, mediaId: UUID, large: Boolean): String =
        "im:msg-thumb:$accountId:$roomId:$messageId:$mediaId:${if (large) "lg" else "sm"}"

    fun stickerStill(accountId: UUID, stickerId: UUID, mimeType: String): String =
        "im:sticker:$accountId:$stickerId:$mimeType"
}

private class ImImageKeyer : Keyer<ImImageRequest> {
    override fun key(data: ImImageRequest, options: Options): String = data.cacheKey
}

private class ImImageDiskCache(rootDir: File) {
    private val baseDir = File(rootDir, "im-image-cache")

    private fun fileFor(accountId: UUID, cacheKey: String): File {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(cacheKey.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
        return File(File(baseDir, accountId.toString()), "$digest.img")
    }

    suspend fun read(accountId: UUID, cacheKey: String): Bitmap? = withContext(Dispatchers.IO) {
        val file = fileFor(accountId, cacheKey)
        if (!file.isFile || file.length() <= 0L) return@withContext null
        runCatching {
            file.setLastModified(System.currentTimeMillis())
            BitmapFactory.decodeFile(file.absolutePath)
        }.getOrNull()
    }

    suspend fun write(accountId: UUID, cacheKey: String, bitmap: Bitmap) = withContext(Dispatchers.IO) {
        runCatching {
            val target = fileFor(accountId, cacheKey)
            target.parentFile?.mkdirs()
            val tmp = File(target.parentFile, "${target.name}.tmp")
            val format = if (bitmap.hasAlpha()) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG
            val quality = if (format == Bitmap.CompressFormat.PNG) 100 else 90
            FileOutputStream(tmp).use { out ->
                if (!bitmap.compress(format, quality, out)) {
                    tmp.delete()
                    return@runCatching
                }
            }
            if (!tmp.renameTo(target)) {
                target.delete()
                if (!tmp.renameTo(target)) tmp.delete()
            }
        }
    }

    fun clear(accountId: UUID? = null) {
        runCatching {
            if (accountId == null) {
                baseDir.deleteRecursively()
            } else {
                File(baseDir, accountId.toString()).deleteRecursively()
            }
        }
    }
}

/**
 * 桥接 `im-client` 鉴权下载与按账号隔离磁盘缓存的 Coil 3 自定义 Fetcher：
 * - 优先命中按账号隔离的本地磁盘缓存，避免重进聊天/重启应用时重复触发服务端资源鉴权与限流；
 * - 未命中时走 `im-client` 鉴权下载并写回本地磁盘缓存；
 * - 叠加同 Key 并发请求去重（in-flight coalescing），防止多个列表项同时重复下载解码同一头像或图片；
 * - 解码后的 Bitmap 由 Coil 3 `MemoryCache`（25% 堆内存 LRU + `onTrimMemory` 自动回收）统一托管。
 */
private class ImImageFetcher(
    private val data: ImImageRequest,
    private val model: NativeModel,
    private val diskCache: ImImageDiskCache,
    private val inFlight: ConcurrentHashMap<String, Deferred<Bitmap?>>,
) : Fetcher {
    override suspend fun fetch(): FetchResult? {
        val key = data.cacheKey
        val bitmap = coalesce(key) {
            diskCache.read(data.accountId, key)?.let { return@coalesce it }
            val loaded = when (data) {
                is ImImageRequest.UserAvatar -> {
                    val directory = model.directProfiles ?: return@coalesce null
                    directory.downloads.withPermit { model.avatar(data.display) }
                }

                is ImImageRequest.GroupAvatar -> {
                    model.groupPreview(data.view)
                }

                is ImImageRequest.MessageThumbnail -> {
                    model.thumbnail(data.roomId, data.messageId, data.mediaId, data.large)
                }

                is ImImageRequest.StickerStill -> {
                    (model.stickerPreview(data.sticker) as? DisplayImage.Still)?.image
                }
            }
            if (loaded != null) {
                diskCache.write(data.accountId, key, loaded)
            }
            loaded
        } ?: return null

        return ImageFetchResult(
            image = bitmap.asImage(),
            isSampled = true,
            dataSource = DataSource.DISK,
        )
    }

    private suspend fun coalesce(key: String, block: suspend () -> Bitmap?): Bitmap? {
        val existing = inFlight[key]
        if (existing != null) {
            return existing.await()
        }
        val deferred = CompletableDeferred<Bitmap?>()
        val raced = inFlight.putIfAbsent(key, deferred)
        if (raced != null) {
            return raced.await()
        }
        return try {
            val result = coroutineScope { block() }
            deferred.complete(result)
            result
        } catch (cancelled: CancellationException) {
            deferred.cancel(cancelled)
            throw cancelled
        } catch (t: Throwable) {
            deferred.complete(null)
            throw t
        } finally {
            inFlight.remove(key, deferred)
        }
    }

    class Factory(
        private val model: NativeModel,
        private val diskCache: ImImageDiskCache,
        private val inFlight: ConcurrentHashMap<String, Deferred<Bitmap?>>,
    ) : Fetcher.Factory<ImImageRequest> {
        override fun create(data: ImImageRequest, options: Options, imageLoader: ImageLoader): Fetcher =
            ImImageFetcher(data, model, diskCache, inFlight)
    }
}

/**
 * 与 `NativeModel` 生命周期绑定的 Coil 3 图片管线：
 * - 统一 25% 堆内存 LRU 缓存（自动响应 Android `onTrimMemory`）+ 按账号隔离的本地磁盘缓存；
 * - 账号切换 / 退出登录时清空内存与对应账号磁盘缓存，严防跨账号串图；
 * - 提供同步读缓存 + 异步加载接口，列表回滚命中缓存时 0 帧闪烁。
 */
internal class ImImagePipeline(
    context: Context,
    model: NativeModel,
) {
    private val appContext = context.applicationContext
    private val diskCache = ImImageDiskCache(appContext.cacheDir)
    private val inFlight = ConcurrentHashMap<String, Deferred<Bitmap?>>()

    val imageLoader: ImageLoader = ImageLoader.Builder(appContext)
        .memoryCache {
            MemoryCache.Builder()
                .maxSizePercent(appContext, 0.25)
                .build()
        }
        // 磁盘缓存由 ImImageDiskCache 按账号隔离管理，退出或切号时精确清理。
        .diskCachePolicy(CachePolicy.DISABLED)
        .components {
            add(ImImageKeyer())
            add(ImImageFetcher.Factory(model, diskCache, inFlight))
            if (Build.VERSION.SDK_INT >= 28) {
                add(AnimatedImageDecoder.Factory())
            } else {
                add(GifDecoder.Factory())
            }
        }
        .build()

    fun peekCachedBitmap(cacheKey: String): Bitmap? =
        imageLoader.memoryCache?.get(MemoryCache.Key(cacheKey))?.image?.toBitmap()

    suspend fun loadBitmap(request: ImImageRequest): Bitmap? {
        peekCachedBitmap(request.cacheKey)?.let { return it }
        val coilRequest = ImageRequest.Builder(appContext)
            .data(request)
            .memoryCacheKey(request.cacheKey)
            .memoryCachePolicy(CachePolicy.ENABLED)
            .diskCachePolicy(CachePolicy.DISABLED)
            .build()
        return when (val result = imageLoader.execute(coilRequest)) {
            is SuccessResult -> result.image.toBitmap()
            else -> null
        }
    }

    fun clearMemoryCache() {
        inFlight.values.forEach { it.cancel() }
        inFlight.clear()
        imageLoader.memoryCache?.clear()
    }

    fun clearDiskCache(accountId: UUID? = null) {
        diskCache.clear(accountId)
    }

    fun shutdown() {
        clearMemoryCache()
        imageLoader.shutdown()
    }
}

/**
 * 组合层零闪烁图片读取 Hook：
 * - 首次组合即同步查询 Coil `MemoryCache`，滚动回看已解码的头像/消息图/贴纸 0 帧命中无占位闪烁；
 * - 未命中时自动触发 Coil 3 异步 Fetcher（带同 Key 去重、按账号磁盘缓存与退避重试，避免瞬态失败或 429 后永久卡在占位图）。
 */
@Composable
internal fun rememberImBitmap(
    model: NativeModel,
    request: ImImageRequest?,
    retryKey: Any = Unit,
): Bitmap? {
    if (request == null) return null
    val context = LocalContext.current
    val pipeline = remember(model, context) { model.imagePipeline(context) }
    val key = request.cacheKey
    var bitmap by remember(key) { mutableStateOf(pipeline.peekCachedBitmap(key)) }

    LaunchedEffect(key, retryKey) {
        val cached = pipeline.peekCachedBitmap(key)
        if (cached != null) {
            bitmap = cached
            return@LaunchedEffect
        }
        val retryDelays = when (request) {
            // MessageThumbnail 内部已自带退避重试，外层仅保留温和兜底避免请求放大。
            is ImImageRequest.MessageThumbnail -> longArrayOf(6000L, 18000L)
            else -> longArrayOf(1500L, 4000L, 8000L, 16000L)
        }
        for (attempt in 0..retryDelays.size) {
            val loaded = try {
                pipeline.loadBitmap(request)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                null
            }
            if (loaded != null) {
                bitmap = loaded
                return@LaunchedEffect
            }
            if (attempt < retryDelays.size) {
                delay(retryDelays[attempt])
            }
        }
    }
    return bitmap
}
