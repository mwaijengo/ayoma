package com.ayomaayoma

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.view.Surface
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLivePlaybackSpeedControl
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.drm.DefaultDrmSessionManager
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.exoplayer.drm.FrameworkMediaDrm
import androidx.media3.exoplayer.drm.HttpMediaDrmCallback
import androidx.media3.exoplayer.drm.LocalMediaDrmCallback
import androidx.media3.exoplayer.drm.MediaDrmCallback
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.trackselection.AdaptiveTrackSelection
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import okhttp3.ConnectionPool
import okhttp3.OkHttpClient
import okhttp3.Request
import java.security.SecureRandom
import java.security.cert.X509Certificate
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManager
import javax.net.ssl.X509TrustManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLDecoder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** What the server's `/playback` endpoint returns, as sent from Dart. */
data class PlayerSource(
    val url: String,
    val streamType: String,
    val headers: Map<String, String>,
    val drmType: String,
    val licenseUrl: String,
    val licenseHeaders: Map<String, String>,
    val clearKeys: List<Pair<String, String>>,
    val maxHeight: Int,
    val muted: Boolean,
    val audioOnly: Boolean = false,
) {
    companion object {
        fun from(args: Map<*, *>): PlayerSource {
            val drm = args["drm"] as? Map<*, *> ?: emptyMap<String, Any>()
            val keys = (drm["clearKeys"] as? List<*>).orEmpty().mapNotNull { item ->
                val map = item as? Map<*, *> ?: return@mapNotNull null
                val kid = map["kid"]?.toString().orEmpty()
                val key = map["key"]?.toString().orEmpty()
                if (kid.isEmpty() || key.isEmpty()) null else kid to key
            }
            val audioOnly = args["audioOnly"] == true
            val (url, urlHeaders) = splitUrlHeaders(args["url"]?.toString().orEmpty())
            val headers = urlHeaders + stringMap(args["headers"]).mapKeys { canonicalHeader(it.key) }
            return PlayerSource(
                url = url,
                streamType = args["streamType"]?.toString() ?: "auto",
                headers = mergeHeaders(url, headers, audioOnly = audioOnly),
                drmType = drm["type"]?.toString() ?: "none",
                licenseUrl = drm["licenseUrl"]?.toString().orEmpty(),
                licenseHeaders = stringMap(drm["licenseHeaders"]),
                clearKeys = keys,
                maxHeight = (args["maxHeight"] as? Number)?.toInt() ?: 0,
                muted = args["muted"] == true,
                audioOnly = audioOnly,
            )
        }

        const val BROWSER_USER_AGENT =
            "Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) " +
                "Chrome/124.0.0.0 Mobile Safari/537.36"

        private val browserOnlyHeaders = setOf(
            "sec-fetch-dest", "sec-fetch-mode", "sec-fetch-site", "sec-fetch-user",
            "upgrade-insecure-requests", "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform",
        )

        /** Azam/Nagra `tok_<jwt>` links carry the allowed site inside the token. */
        private val tokenPath = Regex("""/tok_([^.]+)\.([^.]+)\.([^/]+)/""")
        private val mediaPath = Regex("""\.(m3u8?|mpd|mp4|m4v|ts|mkv|webm)$""")
        private val documentPath = Regex("""\.(html?|asp|aspx|cgi|jsp)$""")
        private val iptvPortPath =
            Regex("""^https?://[^/]+:\d{2,5}/(live|stream|play|hls|iptv|channel|ch)/""", RegexOption.IGNORE_CASE)
        private val iptvPortTriple = Regex("""^https?://[^/]+:\d{2,5}/[^/]+/[^/]+/[^/?#]+$""", RegexOption.IGNORE_CASE)
        private val iptvHostPath =
            Regex("""^https?://[^/]+/(live|stream|play|hls|iptv|channel|ch)/[^/?#]+""", RegexOption.IGNORE_CASE)

        /**
         * A real media link (playlist, file, IPTV live path, plain http). These servers answer
         * 403 when a page Referer/Origin is attached. `.php` gateways and `tok_` CDNs are not.
         */
        fun isDirectMedia(url: String): Boolean {
            val trimmed = url.trim()
            if (trimmed.isEmpty() || trimmed.contains(".php", ignoreCase = true)) return false
            if (tokenPath.containsMatchIn(trimmed)) return false
            val uri = runCatching { Uri.parse(trimmed) }.getOrNull() ?: return false
            val path = uri.path.orEmpty().lowercase()
            if (mediaPath.containsMatchIn(path)) return true
            val base = trimmed.substringBefore('#')
            if (iptvPortPath.containsMatchIn(base) || iptvPortTriple.containsMatchIn(base) || iptvHostPath.containsMatchIn(base)) {
                return true
            }
            return uri.scheme.equals("http", ignoreCase = true) && !documentPath.containsMatchIn(path)
        }

        private fun siteOrigin(uri: Uri): String {
            val port = if (uri.port == -1 || uri.port == 80 || uri.port == 443) "" else ":${uri.port}"
            return "${uri.scheme}://${uri.host}$port"
        }

        private fun tokenSite(url: String): String? {
            val payload = tokenPath.find(url)?.groupValues?.getOrNull(2)?.takeIf { it.isNotEmpty() } ?: return null
            return runCatching {
                val json = JSONObject(
                    String(Base64.decode(payload.replace('-', '+').replace('_', '/'), Base64.DEFAULT), Charsets.UTF_8),
                )
                val allowed = listOf("url", "referer", "origin").map { json.optString(it).trim() }.firstOrNull { it.isNotEmpty() }
                    ?: return@runCatching null
                val uri = Uri.parse(allowed)
                if (uri.scheme.isNullOrBlank() || uri.host.isNullOrBlank()) null else siteOrigin(uri)
            }.getOrNull()
        }

        /** What a browser would send for this kind of link, before the channel's own headers. */
        private fun defaultHeaders(url: String, audioOnly: Boolean = false): Map<String, String> {
            val uri = runCatching { Uri.parse(url) }.getOrNull() ?: return emptyMap()
            val scheme = uri.scheme?.lowercase()
            if ((scheme != "http" && scheme != "https") || uri.host.isNullOrEmpty()) return emptyMap()
            val common = linkedMapOf(
                "User-Agent" to BROWSER_USER_AGENT,
                "Accept-Language" to "en-US,en;q=0.9,sw;q=0.8",
                "Connection" to "keep-alive",
            )
            if (audioOnly) {
                common["Accept"] = "*/*"
                common["Icy-MetaData"] = "1"
                return common
            }
            if (isDirectMedia(url)) {
                common["Accept"] = "*/*"
                return common
            }
            val origin = tokenSite(url) ?: siteOrigin(uri)
            return linkedMapOf(
                "Referer" to "$origin/",
                "Origin" to origin,
                "Accept" to "text/html,application/xhtml+xml,application/xml;q=0.9,application/vnd.apple.mpegurl;q=0.8,*/*;q=0.7",
            ) + common
        }

        /**
         * Browser-like defaults for the link, then everything the admin set on top
         * (the admin always wins). Direct media never carries browser-only headers.
         */
        fun mergeHeaders(url: String, explicit: Map<String, String>, audioOnly: Boolean = false): Map<String, String> {
            val merged = LinkedHashMap<String, String>()
            fun put(rawName: String, rawValue: String) {
                val name = canonicalHeader(rawName)
                val value = rawValue.trim()
                if (name.isEmpty() || value.isEmpty()) return
                merged.keys.firstOrNull { it.equals(name, ignoreCase = true) }?.let(merged::remove)
                merged[name] = value
            }
            defaultHeaders(url, audioOnly = audioOnly).forEach(::put)
            explicit.forEach(::put)
            if (audioOnly || isDirectMedia(url)) merged.keys.removeAll { it.lowercase() in browserOnlyHeaders }
            return merged
        }

        private fun stringMap(value: Any?): Map<String, String> =
            (value as? Map<*, *>).orEmpty()
                .mapNotNull { (k, v) -> if (k == null || v == null) null else k.toString() to v.toString() }
                .toMap()

        /**
         * IPTV-style links carry headers after a pipe:
         * `http://host/live.m3u8|User-Agent=VLC/3.0&Referer=https://site/`.
         * Headers set on the channel itself take priority over these.
         */
        fun splitUrlHeaders(raw: String): Pair<String, Map<String, String>> {
            val trimmed = raw.trim()
            val pipe = trimmed.indexOf('|')
            if (pipe < 0) return normalizePlaybackUrl(trimmed) to emptyMap()
            val headers = trimmed.substring(pipe + 1).split('&').mapNotNull { part ->
                val eq = part.indexOf('=')
                if (eq <= 0) return@mapNotNull null
                val name = decode(part.substring(0, eq)).trim()
                val value = decode(part.substring(eq + 1)).trim()
                if (name.isEmpty() || value.isEmpty()) null else canonicalHeader(name) to value
            }.toMap()
            return normalizePlaybackUrl(trimmed.substring(0, pipe).trim()) to headers
        }

        /**
         * Plays http and https the same way. A link with no scheme is treated as http.
         * Scheme case is normalized so `HTTP://` and `HTTPS://` both open.
         */
        fun normalizePlaybackUrl(raw: String): String {
            var url = raw.trim().replace(" ", "%20")
            if (url.startsWith("//")) url = "http:$url"
            val marker = "://"
            val schemeEnd = url.indexOf(marker)
            if (schemeEnd <= 0) return "http://$url"
            val scheme = url.substring(0, schemeEnd).lowercase()
            return if (scheme == "http" || scheme == "https") {
                scheme + url.substring(schemeEnd)
            } else {
                url
            }
        }

        private fun decode(value: String): String =
            runCatching { URLDecoder.decode(value.replace("+", "%2B"), "UTF-8") }.getOrDefault(value)

        fun canonicalHeader(name: String): String = when (name.trim().lowercase()) {
            "user-agent", "useragent", "user_agent" -> "User-Agent"
            "referer", "referrer" -> "Referer"
            "origin" -> "Origin"
            "cookie" -> "Cookie"
            "authorization" -> "Authorization"
            "accept" -> "Accept"
            "accept-language" -> "Accept-Language"
            "connection" -> "Connection"
            "content-type" -> "Content-Type"
            "x-requested-with" -> "X-Requested-With"
            // Nagra / SokaMax Widevine licence auth
            "nv-authorizations" -> "nv-authorizations"
            else -> name.trim()
        }
    }
}

/** Method channel `ayoma/player`; each player streams events on `ayoma/player/<id>`. */
@OptIn(UnstableApi::class)
class AyomaPlayerPlugin(
    private val context: Context,
    private val messenger: BinaryMessenger,
    private val textures: TextureRegistry,
    private val keepScreenOn: (Boolean) -> Unit,
) : MethodChannel.MethodCallHandler {
    private val players = HashMap<Long, AyomaPlayer>()
    private var nextAudioId = -100L
    private val channel = MethodChannel(messenger, "ayoma/player")
    private val http: OkHttpClient by lazy { streamClient() }

    /**
     * Playback client for every http and https stream. Cleartext is allowed, and
     * https certificates that Android would reject (self-signed or a mismatched
     * name) are still accepted so the channel can open.
     */
    private fun streamClient(): OkHttpClient {
        val trustAll = object : X509TrustManager {
            override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) {}
            override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {}
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        }
        val ssl = SSLContext.getInstance("TLS").apply {
            init(null, arrayOf<TrustManager>(trustAll), SecureRandom())
        }
        return OkHttpClient.Builder()
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(20, TimeUnit.SECONDS)
            .connectionPool(ConnectionPool(8, 5, TimeUnit.MINUTES))
            .retryOnConnectionFailure(true)
            .followRedirects(true)
            .followSslRedirects(true)
            .sslSocketFactory(ssl.socketFactory, trustAll)
            .hostnameVerifier { _, _ -> true }
            .build()
    }

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "create" -> {
                    val source = PlayerSource.from(call.arguments as Map<*, *>)
                    if (source.audioOnly) {
                        val id = nextAudioId--
                        val events = EventChannel(messenger, "ayoma/player/$id")
                        players[id] = AyomaPlayer(context, http, null, events, source)
                        result.success(id)
                    } else {
                        val producer = textures.createSurfaceProducer()
                        val id = producer.id()
                        val events = EventChannel(messenger, "ayoma/player/$id")
                        players[id] = AyomaPlayer(context, http, producer, events, source)
                        result.success(id)
                    }
                }
                "play" -> withPlayer(call, result) { it.play() }
                "pause" -> withPlayer(call, result) { it.pause() }
                "setMuted" -> withPlayer(call, result) { it.setMuted(call.argument<Boolean>("muted") == true) }
                "setVolume" -> withPlayer(call, result) {
                    it.setVolume((call.argument<Number>("volume")?.toFloat() ?: 1f).coerceIn(0f, 1f))
                }
                "setMaxHeight" -> withPlayer(call, result) { it.setMaxHeight(call.argument<Int>("maxHeight") ?: 0) }
                "retry" -> withPlayer(call, result) { it.retry() }
                "keepScreenOn" -> {
                    keepScreenOn(call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "dispose" -> {
                    players.remove(idOf(call))?.release()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("PLAYER", e.message ?: e.toString(), null)
        }
    }

    private fun idOf(call: MethodCall): Long = (call.argument<Number>("id") ?: Long.MIN_VALUE).toLong()

    private inline fun withPlayer(call: MethodCall, result: MethodChannel.Result, action: (AyomaPlayer) -> Unit) {
        val player = players[idOf(call)]
        if (player == null) {
            result.error("NO_PLAYER", "Player not found", null)
            return
        }
        action(player)
        result.success(null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        players.values.forEach { it.release() }
        players.clear()
    }
}

@OptIn(UnstableApi::class)
class AyomaPlayer(
    context: Context,
    private val http: OkHttpClient,
    private val producer: TextureRegistry.SurfaceProducer?,
    private val events: EventChannel,
    private val source: PlayerSource,
) : Player.Listener, TextureRegistry.SurfaceProducer.Callback, EventChannel.StreamHandler {
    private var sink: EventChannel.EventSink? = null
    private val pending = ArrayList<Map<String, Any?>>()
    private val player: ExoPlayer
    private val handler = Handler(Looper.getMainLooper())
    private var autoRetries = 0
    private var surfaceWidth = 0
    private var surfaceHeight = 0
    private var attachedSurface: Surface? = null
    private var released = false
    private var resolvedUrl: String = source.url

    /** Resolved MIME type (or [PROGRESSIVE]); null while a probe is still running. */
    private var format: String? = null
    private var triedFallback = false

    init {
        // DefaultDataSource adds udp://, content:// and data: on top of OkHttp for http(s).
        val streamData = DefaultDataSource.Factory(context, dataSource(http, source.headers))
        val mediaSources = DefaultMediaSourceFactory(context)
            .setDataSourceFactory(streamData)
            .setLoadErrorHandlingPolicy(DefaultLoadErrorHandlingPolicy(LOAD_RETRIES))
        drmSessionManager(http)?.let { manager -> mediaSources.setDrmSessionManagerProvider { manager } }

        val renderers = DefaultRenderersFactory(context)
            .setEnableDecoderFallback(true)
            .forceEnableMediaCodecAsynchronousQueueing()

        // Holds enough ahead that short dips never empty the audio buffer (scratchy sound).
        // Audio-only radio uses a faster startup buffer so stations tune in quickly.
        val loadControl = if (source.audioOnly) {
            DefaultLoadControl.Builder()
                .setBufferDurationsMs(6_000, 20_000, 800, 2_000)
                .setPrioritizeTimeOverSizeThresholds(true)
                .setBackBuffer(0, false)
                .build()
        } else {
            DefaultLoadControl.Builder()
                .setBufferDurationsMs(25_000, 55_000, 1_500, 5_000)
                .setPrioritizeTimeOverSizeThresholds(true)
                .setBackBuffer(0, false)
                .build()
        }

        // Start near 360p so the first segments fill cleanly; ABR climbs from there.
        val bandwidth = DefaultBandwidthMeter.Builder(context)
            .setInitialBitrateEstimate(800_000)
            .build()
        val trackSelector = DefaultTrackSelector(
            context,
            AdaptiveTrackSelection.Factory(
                8_000,
                25_000,
                25_000,
                0.7f,
            ),
        )

        // Always plays at normal speed (no catch-up speeding or slowing, which makes sound and
        // motion wobble). After each stall, sits further behind the live edge so it does not repeat.
        val liveSpeed = DefaultLivePlaybackSpeedControl.Builder()
            .setFallbackMinPlaybackSpeed(1f)
            .setFallbackMaxPlaybackSpeed(1f)
            .setTargetLiveOffsetIncrementOnRebufferMs(3_000)
            .build()

        player = ExoPlayer.Builder(context, renderers)
            .setMediaSourceFactory(mediaSources)
            .setLoadControl(loadControl)
            .setBandwidthMeter(bandwidth)
            .setTrackSelector(trackSelector)
            .setLivePlaybackSpeedControl(liveSpeed)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(
                        if (source.audioOnly) C.AUDIO_CONTENT_TYPE_MUSIC else C.AUDIO_CONTENT_TYPE_MOVIE,
                    )
                    .build(),
                true,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()
        // Never ask the display to switch refresh rate mid-stream; that blanks the picture.
        player.videoChangeFrameRateStrategy = C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF
        player.addListener(this)
        player.volume = if (source.muted) 0f else 1f
        if (!source.audioOnly) applyMaxHeight(source.maxHeight)

        events.setStreamHandler(this)
        if (producer != null) {
            producer.setCallback(this)
            // Sized up front for the best quality allowed, so quality changes need no new surface.
            val hd = source.maxHeight == 0 || source.maxHeight > 720
            surfaceWidth = if (hd) 1920 else 1280
            surfaceHeight = if (hd) 1080 else 720
            producer.setSize(surfaceWidth, surfaceHeight)
            attachSurface()
        }

        player.playWhenReady = true
        val lowerUrl = source.url.substringBefore('#').substringBefore('?').lowercase()
        val known = when {
            source.streamType == "hls" -> MimeTypes.APPLICATION_M3U8
            source.streamType == "dash" -> MimeTypes.APPLICATION_MPD
            source.streamType == "smooth" -> MimeTypes.APPLICATION_SS
            source.streamType == "rtsp" -> MimeTypes.APPLICATION_RTSP
            source.streamType == "ts" || source.streamType == "progressive" -> PROGRESSIVE
            source.audioOnly && !lowerUrl.endsWith(".pls") && !lowerUrl.endsWith(".m3u") && !lowerUrl.contains(".m3u8") ->
                PROGRESSIVE
            else -> formatFromUrl(source.url) ?: detected[source.url]
        }
        if (known == WEB_PAGE) {
            sendWebPage()
        } else if (known != null) {
            load(known)
        } else {
            // Links such as …/live.php or …/stream?id=5 hide the format; ask the server once.
            detect(tried = null)
        }
    }

    /** Probes the link off the main thread, then loads whatever it found (never [tried] again). */
    private fun detect(tried: String?) {
        sendState()
        thread(name = "ayoma-probe") {
            val found = probe()?.takeIf { it != tried }
                ?: if (source.audioOnly && tried != PROGRESSIVE) {
                    PROGRESSIVE
                } else if (tried == MimeTypes.APPLICATION_M3U8) {
                    PROGRESSIVE
                } else {
                    MimeTypes.APPLICATION_M3U8
                }
            if (tried != null) detected[source.url] = found
            handler.post {
                if (released) return@post
                if (found == WEB_PAGE) sendWebPage() else load(found)
            }
        }
    }

    /** The link is a website's player page, not a stream; Dart shows it in a WebView. */
    private fun sendWebPage() {
        send(mapOf("event" to "error", "code" to "WEB_PAGE", "drm" to false, "message" to source.url))
    }

    private fun load(format: String) {
        this.format = format
        val builder = MediaItem.Builder().setUri(resolvedUrl)
        if (format != PROGRESSIVE) builder.setMimeType(format)
        player.setMediaItem(builder.build())
        player.prepare()
    }

    /**
     * Fetches the first few KB (following redirects) and decides from the final URL,
     * the Content-Type, or the bytes themselves. Shares the player's connection pool,
     * so the real request right after reuses the same connection.
     */
    private fun probe(): String? = (readProbe(ranged = true) ?: readProbe(ranged = false))
        ?.also { detected[source.url] = it }

    /** A ranged read is faster. Servers that reject Range still get a full request. */
    private fun readProbe(ranged: Boolean): String? = runCatching {
        val request = Request.Builder().url(source.url).apply {
            source.headers.forEach { (name, value) -> header(name, value) }
            if (source.headers.keys.none { it.equals("User-Agent", true) }) header("User-Agent", DEFAULT_USER_AGENT)
            if (ranged) header("Range", "bytes=0-4095")
        }.build()
        http.newCall(request).execute().use { response ->
            if (!response.isSuccessful) return@runCatching null
            formatFromUrl(response.request.url.toString())?.let { return@runCatching it }
            val type = response.header("Content-Type").orEmpty().lowercase()
            if (source.audioOnly && ("x-scpls" in type || "mpegurl" in type)) {
                val body = response.body?.string().orEmpty()
                val extracted = extractPlaylistUrl(body)
                if (extracted != null) {
                    resolvedUrl = extracted
                    return@runCatching formatFromUrl(extracted) ?: PROGRESSIVE
                }
            }
            formatFromContentType(type)?.let { return@runCatching it }
            if ("text/html" in type) return@runCatching if (source.audioOnly) PROGRESSIVE else WEB_PAGE
            val head = ByteArray(4096)
            var read = 0
            response.body?.byteStream()?.let { input ->
                while (read < head.size) {
                    val n = input.read(head, read, head.size - read)
                    if (n <= 0) break
                    read += n
                }
            }
            if (source.audioOnly) {
                val extracted = extractPlaylistUrl(String(head, 0, read, Charsets.UTF_8))
                if (extracted != null) {
                    resolvedUrl = extracted
                    return@runCatching formatFromUrl(extracted) ?: PROGRESSIVE
                }
            }
            formatFromBytes(head, read)
        }
    }.getOrNull()

    private fun dataSource(http: OkHttpClient, headers: Map<String, String>): OkHttpDataSource.Factory {
        val factory = OkHttpDataSource.Factory(http)
        val userAgent = headers.entries.firstOrNull { it.key.equals("User-Agent", ignoreCase = true) }?.value
        factory.setUserAgent(userAgent ?: DEFAULT_USER_AGENT)
        factory.setDefaultRequestProperties(headers.filterKeys { !it.equals("User-Agent", ignoreCase = true) })
        return factory
    }

    private fun drmSessionManager(http: OkHttpClient): DrmSessionManager? {
        val (uuid, callback) = when (source.drmType) {
            "clearkey" -> C.CLEARKEY_UUID to clearKeyCallback(http)
            "widevine" -> C.WIDEVINE_UUID to licenseCallback(http)
            else -> return null
        }
        return DefaultDrmSessionManager.Builder()
            .setUuidAndExoMediaDrmProvider(uuid, mediaDrmProvider)
            .setMultiSession(false)
            .build(callback)
    }

    private fun clearKeyCallback(http: OkHttpClient): MediaDrmCallback {
        if (source.clearKeys.isEmpty()) return licenseCallback(http)
        val keys = JSONArray()
        source.clearKeys.forEach { (kid, key) ->
            keys.put(JSONObject().put("kty", "oct").put("kid", base64Url(kid)).put("k", base64Url(key)))
        }
        val license = JSONObject().put("keys", keys).put("type", "temporary")
        return LocalMediaDrmCallback(license.toString().toByteArray(Charsets.UTF_8))
    }

    /** License servers often check the same Referer/Origin as the stream. */
    private fun licenseCallback(http: OkHttpClient): MediaDrmCallback {
        val headers = source.headers + source.licenseHeaders
        val callback = HttpMediaDrmCallback(source.licenseUrl, dataSource(http, headers))
        headers.forEach { (name, value) -> callback.setKeyRequestProperty(name, value) }
        return callback
    }

    fun play() {
        if (format == null) {
            player.playWhenReady = true
            return
        }
        if (player.playbackState == Player.STATE_IDLE) player.prepare()
        player.play()
    }

    fun pause() = player.pause()

    fun setMuted(muted: Boolean) {
        player.volume = if (muted) 0f else 1f
    }

    fun setVolume(volume: Float) {
        player.volume = volume.coerceIn(0f, 1f)
    }

    fun setMaxHeight(maxHeight: Int) = applyMaxHeight(maxHeight)

    fun retry() {
        handler.removeCallbacksAndMessages(null)
        autoRetries = 0
        restart()
    }

    private fun restart() {
        if (released || format == null) return
        player.seekToDefaultPosition()
        player.prepare()
        player.play()
    }

    private fun applyMaxHeight(maxHeight: Int) {
        val params = player.trackSelectionParameters.buildUpon()
        if (maxHeight > 0) params.setMaxVideoSize(Int.MAX_VALUE, maxHeight) else params.clearVideoSizeConstraints()
        player.trackSelectionParameters = params.build()
    }

    fun release() {
        released = true
        handler.removeCallbacksAndMessages(null)
        events.setStreamHandler(null)
        sink = null
        player.removeListener(this)
        player.release()
        producer?.setCallback(null)
        producer?.release()
        attachedSurface = null
    }

    /** Only hands ExoPlayer a new surface when Flutter actually replaced it. */
    private fun attachSurface() {
        val surface = producer?.surface ?: return
        if (surface === attachedSurface) return
        attachedSurface = surface
        player.setVideoSurface(surface)
    }

    // Player.Listener

    override fun onPlaybackStateChanged(playbackState: Int) {
        if (playbackState == Player.STATE_READY) autoRetries = 0
        sendState()
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) = sendState()

    override fun onMediaMetadataChanged(mediaMetadata: MediaMetadata) {
        val title = listOfNotNull(
            mediaMetadata.title?.toString()?.trim()?.takeIf { it.isNotEmpty() },
            mediaMetadata.displayTitle?.toString()?.trim()?.takeIf { it.isNotEmpty() },
            mediaMetadata.station?.toString()?.trim()?.takeIf { it.isNotEmpty() },
        ).firstOrNull() ?: return
        send(mapOf("event" to "metadata", "title" to title))
    }

    /**
     * Adaptive streams change resolution often. Resizing (and so replacing) the
     * surface each time stalls the decoder, so the surface only ever grows.
     */
    override fun onVideoSizeChanged(videoSize: VideoSize) {
        val surfaceProducer = producer ?: return
        if (videoSize.width == 0 || videoSize.height == 0) return
        val width = (videoSize.width * videoSize.pixelWidthHeightRatio).toInt()
        // The picture is drawn stretched to the surface, so the surface must have the video's
        // shape (4:3, 21:9 …) or it would look squashed. Same-shape quality changes keep it.
        val shapeChanged = kotlin.math.abs(
            (width.toFloat() / videoSize.height) / (surfaceWidth.toFloat() / surfaceHeight) - 1f,
        ) > 0.02f
        if (shapeChanged || width > surfaceWidth || videoSize.height > surfaceHeight) {
            surfaceWidth = width
            surfaceHeight = videoSize.height
            surfaceProducer.setSize(surfaceWidth, surfaceHeight)
            attachSurface()
        }
        send(mapOf("event" to "size", "width" to width, "height" to videoSize.height))
    }

    override fun onPlayerError(error: PlaybackException) {
        if (error.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW) {
            restart()
            return
        }
        // The link is not the chosen or guessed format (e.g. admin picked HLS for a TS link).
        if (error.errorCode in FORMAT_ERRORS && !triedFallback) {
            triedFallback = true
            detected.remove(source.url)
            detect(tried = format)
            return
        }
        if (error.errorCode in RECOVERABLE && autoRetries < AUTO_RETRIES) {
            autoRetries++
            sendState()
            handler.postDelayed({ restart() }, 1_500L * autoRetries)
            return
        }
        send(
            mapOf(
                "event" to "error",
                "code" to error.errorCodeName,
                "drm" to (error.errorCode in 6000..6999),
                "message" to (error.cause?.message ?: error.message ?: error.errorCodeName),
            ),
        )
    }

    private fun sendState() {
        val state = when (player.playbackState) {
            Player.STATE_BUFFERING -> "buffering"
            Player.STATE_READY -> "ready"
            Player.STATE_ENDED -> "ended"
            else -> "idle"
        }
        send(mapOf("event" to "state", "state" to state, "playing" to player.isPlaying))
    }

    // SurfaceProducer.Callback: the surface is torn down when the app is backgrounded.

    override fun onSurfaceAvailable() {
        val surfaceProducer = producer ?: return
        surfaceProducer.setSize(surfaceWidth, surfaceHeight)
        attachSurface()
    }

    override fun onSurfaceCleanup() {
        attachedSurface = null
        player.setVideoSurface(null)
    }

    // EventChannel.StreamHandler

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        pending.forEach { events.success(it) }
        pending.clear()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun send(event: Map<String, Any?>) {
        val target = sink
        if (target == null) pending.add(event) else target.success(event)
    }

    companion object {
        private const val LOAD_RETRIES = 6
        private const val AUTO_RETRIES = 3
        private const val DEFAULT_USER_AGENT = PlayerSource.BROWSER_USER_AGENT
        private const val PROGRESSIVE = "progressive"
        private const val WEB_PAGE = "web_page"

        /** Formats found by probing, so reopening a channel skips the probe. */
        private val detected = ConcurrentHashMap<String, String>()

        private val plsUrl = Regex("""(?im)^File\d+\s*=\s*(https?://\S+)""")
        private val plainUrl = Regex("""(?m)^(https?://\S+)""")

        /** Extracts the first stream URL from `.pls` or simple `.m3u` radio playlists. */
        fun extractPlaylistUrl(text: String): String? {
            if (text.contains("#EXT-X-")) return null
            if (text.contains("[playlist]", ignoreCase = true)) {
                return plsUrl.find(text)?.groupValues?.getOrNull(1)?.trim()
            }
            if (text.trimStart().startsWith("#EXTM3U", ignoreCase = true)) {
                return plainUrl.find(text)?.groupValues?.getOrNull(1)?.trim()
            }
            return null
        }

        private val progressiveExtensions = setOf(
            "mp4", "m4v", "m4a", "mkv", "webm", "mov", "3gp", "ts", "mts", "flv", "mp3", "aac", "ogg", "wav",
        )

        fun formatFromUrl(url: String): String? {
            when (Uri.parse(url).scheme?.lowercase()) {
                "rtsp" -> return MimeTypes.APPLICATION_RTSP
                "udp" -> return PROGRESSIVE
            }
            val path = url.substringBefore('#').substringBefore('?').lowercase()
            val extension = path.substringAfterLast('/').substringAfterLast('.', "")
            return when {
                extension == "m3u8" || extension == "m3u" || path.contains(".m3u8") -> MimeTypes.APPLICATION_M3U8
                extension == "mpd" || path.contains(".mpd") -> MimeTypes.APPLICATION_MPD
                extension == "ism" || extension == "isml" || path.contains(".ism/") -> MimeTypes.APPLICATION_SS
                extension in progressiveExtensions -> PROGRESSIVE
                else -> null
            }
        }

        fun formatFromContentType(type: String): String? = when {
            "mpegurl" in type -> MimeTypes.APPLICATION_M3U8
            "dash+xml" in type -> MimeTypes.APPLICATION_MPD
            "vnd.ms-sstr" in type -> MimeTypes.APPLICATION_SS
            type.startsWith("video/") || type.startsWith("audio/") -> PROGRESSIVE
            else -> null
        }

        fun formatFromBytes(bytes: ByteArray, length: Int): String {
            if (length > 0 && bytes[0] == 0x47.toByte()) return PROGRESSIVE
            val text = String(bytes, 0, length, Charsets.UTF_8).trimStart('\uFEFF', ' ', '\n', '\r', '\t')
            return when {
                text.startsWith("#EXTM3U") || text.contains("#EXT-X-") -> MimeTypes.APPLICATION_M3U8
                text.contains("<MPD") -> MimeTypes.APPLICATION_MPD
                text.contains("<SmoothStreamingMedia") -> MimeTypes.APPLICATION_SS
                text.startsWith("<!DOCTYPE html", ignoreCase = true) || text.contains("<html", ignoreCase = true) -> WEB_PAGE
                else -> PROGRESSIVE
            }
        }

        private val FORMAT_ERRORS = setOf(
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED,
            PlaybackException.ERROR_CODE_PARSING_MANIFEST_MALFORMED,
            PlaybackException.ERROR_CODE_PARSING_MANIFEST_UNSUPPORTED,
        )

        private val RECOVERABLE = setOf(
            PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
            PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT,
            PlaybackException.ERROR_CODE_IO_UNSPECIFIED,
            PlaybackException.ERROR_CODE_TIMEOUT,
            PlaybackException.ERROR_CODE_DECODING_FAILED,
            PlaybackException.ERROR_CODE_AUDIO_TRACK_WRITE_FAILED,
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED,
        )

        /** Widevine L1 needs a secure surface, which a Flutter texture is not. */
        private val mediaDrmProvider = ExoMediaDrm.Provider { uuid ->
            val drm = FrameworkMediaDrm.newInstance(uuid)
            if (uuid == C.WIDEVINE_UUID) {
                runCatching { drm.setPropertyString("securityLevel", "L3") }
            }
            drm
        }

        private val hex = Regex("^[0-9a-fA-F]{32}$")

        /** ClearKey wants base64url without padding; the admin may enter hex. */
        fun base64Url(value: String): String {
            val trimmed = value.trim()
            val bytes = if (hex.matches(trimmed)) {
                ByteArray(16) { i -> trimmed.substring(i * 2, i * 2 + 2).toInt(16).toByte() }
            } else {
                return trimmed.replace('+', '-').replace('/', '_').trimEnd('=')
            }
            return Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
        }
    }
}
