package org.dx340.remote.sources

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.browse.MediaBrowser
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import org.dx340.remote.library.RevisionGuard
import org.dx340.remote.protocol.AuthorizationSession
import org.dx340.remote.library.LibraryIndex

/** Uses only public Android 13 APIs and our real application identity. */
class SourceRegistry(private val context: Context, private val listener: ComponentName, private val uiLibrary: UiLibraryAdapter? = null, private val mangoUiLibrary: UiLibraryAdapter? = null,
                     initialSource: String = PACKAGES.first(), private val changed: () -> Unit) {
    companion object {
        val PACKAGES = listOf("com.ibasso.music", "com.apple.android.music")
        const val MANGO_UI_ROOT = "mango-ui:root"
        const val MANGO_PLAYLIST_UI_ROOT = "mango-ui:playlists"
        const val MANGO_NATIVE_ROOT = "mango-native:root"
    }
    private val main = Handler(Looper.getMainLooper())
    private val apps = SourceApps(PACKAGES) { pkg ->
        val info = context.packageManager.getPackageInfo(pkg, 0)
        info.applicationInfo?.let { SourceApp(it.enabled, info.versionName, info.longVersionCode, info.lastUpdateTime) }
    }
    private val manager = context.getSystemService(MediaSessionManager::class.java)
    private val browsers = mutableMapOf<String, MediaBrowser>()
    private val browserStatus = mutableMapOf<String, String>()
    private val rootSamples = mutableMapOf<String, JSONObject>()
    private val controllers = mutableMapOf<String, MediaController>()
    private val epochs = mutableMapOf<String, String>()
    private val tokens = mutableMapOf<String, android.media.session.MediaSession.Token>()
    private val callbacks = mutableMapOf<String, MediaController.Callback>()
    private val callbackGuard = SourceCallbackGuard()
    private var mangoClock: MangoPlaybackClock? = null
    private val appleQueue = AppleQueue()
    private var watchedAppleEpoch: String? = null
    private val appleSessionStart = AppleSessionStart()
    private val artwork = ArtworkRepository()
    private val items = mutableMapOf<String, LinkedHashMap<String, MediaBrowser.MediaItem>>()
    private data class ItemProof(val parent: String, val page: Int, val fingerprint: String)
    private val proofs = mutableMapOf<String, LinkedHashMap<String, ItemProof>>()
    private val browseRequests = mutableSetOf<SourceRequest<JSONObject>>()
    private val revisionGuard = RevisionGuard()
    private val nativePages = NativeBrowsePageCache({ android.os.SystemClock.elapsedRealtime() })
    var selected = initialSource.also { require(it in PACKAGES) { "MISSING_SOURCE" } }; private set
    val accessError get() = sessionAccess.error
    private var closed = false
    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { refresh() }
    private val sessionAccess = SourceSessionAccess(
        { manager.addOnActiveSessionsChangedListener(sessionsChanged, listener, main) },
        { manager.removeOnActiveSessionsChangedListener(sessionsChanged) }, ::loseSessionAccess)
    val outputVolume = AndroidOutputVolume(context, main, { selected + "|" + epoch(selected) + "|" + version(selected) },
        ::volumeSourceState, changed, ::routeChanged)
    private fun volumeSourceState(): Int? {
        val target = controllers[selected] ?: return null
        if (closed || accessError != null ||
            target.playbackInfo?.playbackType != MediaController.PlaybackInfo.PLAYBACK_TYPE_LOCAL) return null
        return runCatching {
            val sessions = manager.getActiveSessions(listener).map {
                (it.sessionToken == target.sessionToken) to it.playbackState?.state
            }
            if (volumeSessionReady(sessions, allowPaused = true)) sessions.single { it.first }.second else null
        }.getOrNull()
    }
    private var selectionGeneration = 0L
    private val output = PlaybackOutput()
    private val adjacent = MangoAdjacent()

    fun controllerLeft(owner: AuthorizationSession.Lease, last: Boolean) {
        lyricVersions.clear(owner)
        lyricReads.remove(owner)
        if (last) adjacent.clear()
    }

    fun controllerJoined() {
        // A reauthorized phone can still have rows for this source epoch.
        // Retain the public queue revision, never an action or a controller.
        refreshApps()
    }

    /** A replaced app may reuse a version label, a browser ID or even the same path. */
    fun refreshApps(onlySelected: Boolean = false): Boolean {
        if (closed) return false
        val replaced = apps.refresh(if (onlySelected) selected else null)
        if (replaced.isEmpty()) return false
        for (pkg in replaced) {
            // Revoke the old handles before disconnecting, even without an attached session.
            val old = browsers.remove(pkg)
            detach(pkg)
            epochs[pkg] = UUID.randomUUID().toString()
            items.remove(pkg); proofs.remove(pkg); nativePages.invalidate(pkg)
            rootSamples.remove(pkg); browserStatus.remove(pkg)
            runCatching { old?.disconnect() }
            if (pkg == PACKAGES.first()) {
                main.removeCallbacks(retryMango)
                rebinds = 0
                adjacent.clear()
                localLyrics.clear()
                music.invalidate()
                mangoUiLibrary?.invalidateLibrary()
            } else uiLibrary?.invalidateLibrary()
        }
        // A page check only cancels requests whose own source is stale.
        browseRequests.toList().forEach { it.check() }
        if (selected in replaced) outputVolume.control.reset()
        refresh()
        probeBrowsers()
        return true
    }
    fun available(pkg: String) = apps[pkg].available
    fun matchesOutput(op: String, args: JSONObject): Boolean {
        if (args.has("outputRevision") || op == "ADJUST_VOLUME") outputVolume.observeRoute()
        return output.matches(op, args)
    }
    private var rebinds = 0
    private var retiredMangoToken: android.media.session.MediaSession.Token? = null
    private var lastPlayCheck = JSONObject()
    private val routePass = Runnable { refresh() }
    private val retryMango = Runnable {
        val pkg = PACKAGES.first()
        val browser = browsers[pkg]
        if (!closed && accessError == null && browser?.isConnected == false &&
            browserStatus[pkg] != "CONNECTING" && rebinds < 2) {
            rebinds++
            browsers.remove(pkg)
            runCatching { browser.disconnect() }
            probeBrowsers()
        }
    }
    private fun routeChanged() {
        if (closed) return
        output.changed()
        adjacent.clear()
        rebinds = 0
        // Android reports the device list before some players publish the replacement session.
        // Collapse the add/remove burst. These passes may observe state but never start music.
        main.removeCallbacks(routePass)
        main.post(routePass)
        main.postDelayed(routePass, 450)
        main.postDelayed(routePass, 1600)
        scheduleRebind()
    }
    private fun scheduleRebind() {
        main.removeCallbacks(retryMango)
        if (rebinds < 2) main.postDelayed(retryMango, if (rebinds == 0) 900 else 3200)
    }
    private var storageInvalidations = 0L
    private val music = MusicFolder(context, main)
    private val localLyrics = MusicLyrics()
    private val lyricVersions = MusicLyricVersions()
    private val lyricReads = MusicLyricReads { binding, standalone, allowed, done ->
        music.lyrics(binding, allowed, explicitChoice = false, allowStandalone = standalone, done)
    }
    private val storage = StorageVolumeObserver(context, ::invalidateStorageLibrary)

    fun start() {
        storage.start(); refresh(); probeBrowsers()
    }
    fun close() {
        closed = true
        storage.close()
        lyricVersions.clear()
        lyricReads.observe(null)
        music.close()
        PACKAGES.forEach(nativePages::invalidate)
        outputVolume.close()
        callbackGuard.close()
        mangoClock = null
        browseRequests.toList().forEach { it.cancel("SOURCE_NOT_READY") }
        main.removeCallbacksAndMessages(null)
        sessionAccess.close()
        controllers.forEach { (p, c) -> callbacks[p]?.let { c.unregisterCallback(it) } }
        browsers.values.forEach { it.disconnect() }; browsers.clear()
    }
    /** Main-thread boundary; deliberately leaves media sessions and playback intact. */
    fun invalidateStorageLibrary() {
        if (closed) return
        adjacent.clear()
        if (storageInvalidations < Long.MAX_VALUE) storageInvalidations++
        // Retire every source context before cancellation can run reentrant callbacks.
        PACKAGES.forEach { epochs[it] = UUID.randomUUID().toString() }
        localLyrics.clear()
        lyricVersions.clear()
        lyricReads.observe(null)
        music.invalidate()
        items.clear(); proofs.clear(); rootSamples.clear(); revisionGuard.clear()
        PACKAGES.forEach(nativePages::invalidate)
        uiLibrary?.invalidateLibrary(); mangoUiLibrary?.invalidateLibrary()
        browseRequests.toList().forEach { it.cancel("STALE_LIBRARY") }
        outputVolume.control.reset()
    }
    fun storageDiagnostic(): JSONObject = storage.diagnostic().put("libraryInvalidations", storageInvalidations)
    private fun attach(pkg: String, controller: MediaController) {
        if (closed || accessError != null || !available(pkg)) return
        if (pkg == PACKAGES.first() && controller.sessionToken == retiredMangoToken) return
        if (tokens[pkg] == controller.sessionToken) {
            callbackGuard.refreshQueue(pkg) {
                val rows = controller.queue
                if (pkg == PACKAGES.last()) observeAppleQueue(rows)
                if (pkg == PACKAGES.first() && pkg == selected) {
                    try { adjacent.refreshed { mangoWindow(rows, it) } }
                    catch (_: Exception) { adjacent.clear() }
                }
                rows != null
            }
            return
        }
        // Query at attach/explicit refresh and observe availability through the
        // owned callback. Routine capability/state notifications must not repeatedly
        // transfer an entire source queue (including its parcelled descriptions).
        val lease = callbackGuard.replace(pkg, controller.queue != null)
        callbacks[pkg]?.let { controllers[pkg]?.unregisterCallback(it) }
        val nextEpoch = UUID.randomUUID().toString()
        if (pkg == PACKAGES.last()) appleSessionStart.attached(epoch(pkg), nextEpoch, pkg in controllers)
        epochs[pkg] = nextEpoch; tokens[pkg] = controller.sessionToken
        items.remove(pkg); proofs.remove(pkg); nativePages.invalidate(pkg)
        controllers[pkg] = controller
        val clock = if (pkg == PACKAGES.first()) {
            mangoClock = if (runCatching { supportedMangoVersion() }.getOrDefault(false)) MangoPlaybackClock() else null
            mangoClock
        } else null
        fun observe(state: PlaybackState?) {
            clock ?: return
            val tick = state?.mangoTick()
            val track = if (tick == null) null else controller.metadata?.let { song(pkg, it, state) }
            clock.playback(tick, track, android.os.SystemClock.elapsedRealtime())
        }
        val cb = object : MediaController.Callback() {
            override fun onPlaybackStateChanged(state: PlaybackState?) = callbackGuard.dispatch(lease) {
                observe(state)
                changed()
            }
            override fun onMetadataChanged(metadata: android.media.MediaMetadata?) = callbackGuard.dispatch(lease) {
                if (clock != null && metadata != null) controller.playbackState?.let {
                    clock.metadata(song(pkg, metadata, it), android.os.SystemClock.elapsedRealtime())
                }
                changed()
            }
            override fun onQueueChanged(queue: MutableList<android.media.session.MediaSession.QueueItem>?) =
                callbackGuard.queueChanged(lease, queue != null) {
                    if (pkg == PACKAGES.first()) adjacent.clear()
                    if (pkg == PACKAGES.last()) observeAppleQueue(queue)
                    changed()
                }
            override fun onAudioInfoChanged(info: MediaController.PlaybackInfo) = callbackGuard.dispatch(lease, changed)
            override fun onSessionDestroyed() {
                if (!callbackGuard.retire(lease)) return
                if (pkg == PACKAGES.first()) {
                    retiredMangoToken = tokens[pkg]
                    if (browsers[pkg]?.isConnected == true && browsers[pkg]?.sessionToken == retiredMangoToken) {
                        browsers.remove(pkg)?.disconnect()
                        browserStatus[pkg] = "SESSION_ENDED"
                        main.post { probeBrowsers() }
                    }
                }
                detach(pkg)
                main.post { refresh() }
                changed()
            }
        }
        callbacks[pkg] = cb; controller.registerCallback(cb, main)
        if (clock != null) observe(controller.playbackState)
    }
    private fun detach(pkg: String) {
        val old = controllers.remove(pkg) ?: return
        if (pkg == PACKAGES.first()) {
            mangoClock = null
            localLyrics.clear()
        }
        if (pkg == selected) {
            lyricVersions.clear()
            lyricReads.observe(null)
        }
        callbackGuard.invalidate(pkg)
        callbacks.remove(pkg)?.let { runCatching { old.unregisterCallback(it) } }
        tokens.remove(pkg)
        epochs[pkg] = UUID.randomUUID().toString()
        items.remove(pkg); proofs.remove(pkg); nativePages.invalidate(pkg)
        if (selected == pkg) outputVolume.control.reset()
    }
    fun refresh() {
        if (closed) return
        if (music.refreshGrant()) invalidateStorageLibrary()
        try {
            // Startup can precede the user's grant. Retry registration on recovery.
            sessionAccess.refresh { manager.getActiveSessions(listener).filter { it.packageName in PACKAGES } }?.let { live ->
                // Respect Android's session priority. A later inactive controller for the
                // same package must never displace an active one on every refresh.
                for (pkg in PACKAGES) {
                    if (!available(pkg)) continue
                    val active = live.firstOrNull { it.packageName == pkg &&
                        (pkg != PACKAGES.first() || it.sessionToken != retiredMangoToken) }
                    val browser = browsers[pkg]
                    val candidate = active ?: browser?.takeIf { it.isConnected }?.let {
                        MediaController(context, it.sessionToken)
                    }
                    if (candidate != null) attach(pkg, candidate) else detach(pkg)
                }
            }
        } catch (_: SecurityException) { sessionAccess.permissionDenied() }
        changed()
    }
    private fun loseSessionAccess() {
        adjacent.clear()
        lyricReads.observe(null)
        // Stop pending native callbacks even if permission is restored before they arrive.
        browseRequests.toList().forEach { it.cancel("PERMISSION_REVOKED") }
        callbackGuard.invalidateAll()
        mangoClock = null
        controllers.forEach { (pkg, controller) -> callbacks[pkg]?.let { runCatching { controller.unregisterCallback(it) } } }
        controllers.clear(); tokens.clear(); callbacks.clear(); items.clear(); proofs.clear(); rootSamples.clear()
        PACKAGES.forEach(nativePages::invalidate)
        PACKAGES.forEach { epochs[it] = UUID.randomUUID().toString() }
        outputVolume.control.reset()
    }
    fun probeBrowsers() {
        if (closed) return
        for (pkg in PACKAGES) {
            if (!available(pkg) || browsers.containsKey(pkg)) continue
            val services = context.packageManager.queryIntentServices(Intent("android.media.browse.MediaBrowserService").setPackage(pkg), PackageManager.GET_META_DATA)
            val service = services.firstOrNull { it.serviceInfo.exported }
            if (service == null) { browserStatus[pkg] = "NO_EXPORTED_BROWSER"; continue }
            val component = ComponentName(pkg, service.serviceInfo.name)
            browserStatus[pkg] = "CONNECTING"
            lateinit var browser: MediaBrowser
            browser = MediaBrowser(context, component, object : MediaBrowser.ConnectionCallback() {
                override fun onConnected() {
                    if (closed || browsers[pkg] !== browser) return
                    val b = browser
                    rootSamples.remove(pkg)
                    browserStatus[pkg] = "CONNECTED"
                    if (pkg == PACKAGES.first()) { rebinds = 0; main.removeCallbacks(retryMango) }
                    refresh()
                    val probeEpoch = epoch(pkg)
                    val callback = object : MediaBrowser.SubscriptionCallback() {
                        override fun onChildrenLoaded(parentId: String, children: MutableList<MediaBrowser.MediaItem>) {
                            if (closed || browsers[pkg] !== b || !b.isConnected) return
                            b.unsubscribe(parentId, this)
                            if (epoch(pkg) != probeEpoch) return
                            rootSamples[pkg] = JSONObject().put("root", parentId).put("count", children.size).put("items", JSONArray().apply {
                                children.take(50).forEach { put(JSONObject().put("id", it.mediaId).put("title", it.description.title?.toString()).put("browsable", it.isBrowsable).put("playable", it.isPlayable)) }
                            }); changed()
                        }
                        override fun onError(parentId: String) { if (closed || browsers[pkg] !== b || !b.isConnected) return; b.unsubscribe(parentId, this); if (epoch(pkg) != probeEpoch) return; rootSamples[pkg] = JSONObject().put("error", "BROWSE_DENIED"); changed() }
                    }
                    b.subscribe(b.root, callback)
                    main.postDelayed({
                        if (closed || browsers[pkg] !== b) return@postDelayed
                        runCatching { if (b.isConnected) b.unsubscribe(b.root, callback) }
                        if (epoch(pkg) == probeEpoch && !rootSamples.containsKey(pkg)) { rootSamples[pkg] = JSONObject().put("error", "SOURCE_TIMEOUT"); changed() }
                    }, 8000)
                }
                private fun unavailable(reason: String) {
                    if (closed || browsers[pkg] !== browser) return
                    nativePages.invalidate(pkg)
                    rootSamples.remove(pkg)
                    browserStatus[pkg] = reason
                    if (pkg == PACKAGES.first()) scheduleRebind()
                    refresh()
                }
                override fun onConnectionFailed() = unavailable("CLIENT_DENIED_OR_FAILED")
                override fun onConnectionSuspended() = unavailable("SUSPENDED")
            }, null)
            browsers[pkg] = browser
            try { browser.connect() } catch (e: Exception) { browserStatus[pkg] = "FAILED:${e.javaClass.simpleName}"; if (pkg == PACKAGES.first()) scheduleRebind() }
        }
        changed()
    }
    fun epoch(pkg: String) = epochs.getOrPut(pkg) { UUID.randomUUID().toString() }
    fun externalStateChanged() {
        if (music.refreshGrant()) invalidateStorageLibrary()
        changed()
    }
    // Apple Music 7.1 can accept the browser but deny its root subscription.
    // Require actual source rows before offering direct browsing or native item selection.
    private fun nativeLibrary(pkg: String): Boolean = browsers[pkg]?.isConnected == true &&
        (pkg != PACKAGES[1] || (rootSamples[pkg]?.optInt("count", 0) ?: 0) > 0)
    private fun usingUi(pkg: String) = pkg == PACKAGES[1] && uiLibrary?.enabled == true && !nativeLibrary(pkg)
    private fun supports(pkg: String, flag: Long) = ((controllers[pkg]?.playbackState?.actions ?: 0L) and flag) != 0L
    private fun sourceName(pkg: String) = if (pkg == PACKAGES.first()) "Mango Player" else "Apple Music"
    fun capabilities(pkg: String, volume: JSONObject? = null): JSONObject = if (!available(pkg)) {
        apps[pkg].unavailableCapabilities(sourceName(pkg))
    } else JSONObject().apply {
        val sessionReady = !closed && accessError == null
        val verification = context.getSharedPreferences("source-verification", Context.MODE_PRIVATE)
        val player = controllers[pkg]
        val playback = player?.playbackState
        val normal = playback?.state == PlaybackState.STATE_PAUSED || playback?.state == PlaybackState.STATE_PLAYING
        val recoverable = pkg == PACKAGES.first() && player != null && MangoResume.stalled(playback?.state) &&
            nativeSelectionSupported(pkg) && callbackGuard.canReadQueue(pkg) && mangoTrack(player, playback) != null
        put("canPlay", recoverable || (normal && (supports(pkg, PlaybackState.ACTION_PLAY) ||
            (pkg == PACKAGES[0] && verification.getString("mangoObservedPlayVersion", null) == version(pkg)))))
        if (recoverable) put("restartCurrent", true)
        put("canPause", player != null && (supports(pkg, PlaybackState.ACTION_PAUSE) ||
            (pkg == PACKAGES[0] && verification.getString("mangoPauseVersion", null) == version(pkg))))
        put("canNext", supports(pkg, PlaybackState.ACTION_SKIP_TO_NEXT)); put("canPrevious", supports(pkg, PlaybackState.ACTION_SKIP_TO_PREVIOUS))
        put("canSeek", supports(pkg, PlaybackState.ACTION_SEEK_TO)); put("canReadQueue", callbackGuard.canReadQueue(pkg))
        put("continuousQueue", true)
        put("canPlayQueueItem", supports(pkg, PlaybackState.ACTION_SKIP_TO_QUEUE_ITEM))
        val musicAvailable = pkg == PACKAGES.first() && music.available && storage.active
        if (sessionReady && music.available && storage.active) {
            put("canReadMusicLyrics", true)
            put("canChooseMusicLyrics", true)
        }
        if (pkg == PACKAGES.first()) {
            put("canBrowseMusicFolder", musicAvailable)
            put("canBrowseMangoCategories", nativeLibrary(pkg))
            put("canPlayMusicFile", musicAvailable && mangoUiLibrary?.ready == true && player != null)
        }
        val assisted = if (pkg == PACKAGES.first()) mangoUiLibrary else uiLibrary
        if (assisted?.wakeEnabled == true) put("canWakeForLibrary", true)
        if (usingUi(pkg) && assisted?.supportsAppleSections == true) {
            put("appleSections", true)
            if (assisted.wakeEnabled) put("appleGridReturn", true)
            if (sessionReady && player == null && assisted.wakeEnabled && storage.active)
                put("appleSessionPending", true)
            if (sessionReady && player != null && storage.active && assisted.wakeEnabled &&
                appleSessionStart.needsPageCheck(epoch(pkg), assisted.needsWake))
                put("appleCheckPage", true)
            put("canReadCovers", assisted.coverPreviews)
        }
        put("canBrowse", musicAvailable || nativeLibrary(pkg) || (usingUi(pkg) && uiLibrary?.ready == true))
        put("canPlayNativeItem", nativeSelectionSupported(pkg))
        // Older controllers keep Mango's read-only queue. Never fetch the
        // queue from a routine capability report to infer support.
        if (pkg == PACKAGES.first() && sessionReady && player != null &&
            mangoQueueEnabled(optBoolean("canPlayNativeItem"), playback)) put("canPlayMangoQueue", true)
        put("canPlayItem", nativeSelectionSupported(pkg) || (usingUi(pkg) && uiLibrary?.ready == true) || (pkg == PACKAGES[0] && mangoUiLibrary?.ready == true))
        put("browseMode", if (usingUi(pkg)) "ui-assisted" else "direct")
        put("canBrowseFolders", pkg == PACKAGES[0] && mangoUiLibrary?.ready == true)
        if (pkg == PACKAGES[0] && mangoUiLibrary?.enabled == true) put("uiBrowseReason", mangoUiLibrary.explanation)
        put("canSearch", false)
        put("canAdjustVolume", pkg == selected && (volume ?: outputVolume.state()).let {
            it.optBoolean("verified") || it.has("levelToken")
        })
        put("canResume", false); put("canColdLaunch", false)
        put("canShuffle", false); put("canRepeat", false)
        put("reason", if (usingUi(pkg)) uiLibrary?.explanation else "Actions reflect advertised/observed source APIs; physical acceptance remains separate.")
        if (!storage.active) {
            put("canPlayNativeItem", false); put("canPlayItem", false); put("canPlayQueueItem", false)
            put("reason", "Storage-change monitoring unavailable. Restart the companion before selecting library or queue items.")
        }
        if (!sessionReady) {
            // A connected browser or saved Mango verification must not keep controls enabled.
            keys().asSequence().filter { it.startsWith("can") }.toList().forEach { put(it, false) }
            remove("uiBrowseReason")
            put("reason", "On DX340, enable playback session access in Notification access settings, then refresh.")
        }
    }
    fun sources(includeProbe: Boolean = true): JSONArray = JSONArray().apply { PACKAGES.forEach { pkg ->
        val app = apps[pkg]
        put(JSONObject().put("id", pkg).put("name", sourceName(pkg))
            .put("installed", app.available).put("availability", app.availability)
            .put("version", app.versionLabel).put("sourceEpoch", epoch(pkg))
            .put("browser", browserStatus[pkg] ?: "NOT_PROBED")
            .apply { if (includeProbe) put("rootProbe", rootSamples[pkg] ?: JSONObject.NULL) }
            .put("capabilities", capabilities(pkg)))
    } }
    /** Bind one visible time observation to a complete, still-playing Mango recording. */
    fun mangoTimeTarget(): MangoTime? {
        if (closed || selected != PACKAGES.first() || mangoClock == null || accessError != null || !available(selected)) return null
        val controller = controllers[selected] ?: return null
        val p = controller.playbackState ?: return null
        if (p.state != PlaybackState.STATE_PLAYING) return null
        val m = controller.metadata ?: return null
        val sample = clockSample(m, p) ?: return null
        val current = song(selected, m, p)
        return MangoTime(sample.key, current.title, current.artist, current.album, current.duration)
    }

    /** Reuse a validated visible Mango timer. This never queries or wakes a source. */
    fun observeMangoTime(key: String, elapsed: Long, observedAt: Long) {
        if (!closed && selected == PACKAGES.first() && accessError == null) {
            mangoClock?.visibleTime(key, elapsed, observedAt)
        }
    }

    /** No artwork, accessibility work or host writes on an opt-in lock-screen clock tick. */
    fun lyricClock(): LyricClockSample? {
        if (closed || accessError != null || !available(selected)) return null
        val c = controllers[selected] ?: return null
        val p = c.playbackState ?: return null
        val m = c.metadata ?: return null
        return clockSample(m, p)
    }

    private fun PlaybackState.mangoTick() =
        if (state == PlaybackState.STATE_PLAYING && playbackSpeed == 1f)
            MangoPlaybackClock.Tick(activeQueueItemId, position, lastPositionUpdateTime) else null

    private fun progress(m: android.media.MediaMetadata?, p: PlaybackState?, duration: Long): PlaybackPosition {
        val now = android.os.SystemClock.elapsedRealtime()
        if (selected == PACKAGES.first() && m != null && p != null) {
            p.mangoTick()?.let { tick ->
                mangoClock?.estimate(song(selected, m, p), tick, now)?.let { return it }
            }
        }
        return PlaybackPosition.snapshot(p?.position ?: -1, duration,
            p?.playbackSpeed?.toDouble() ?: 0.0, p?.state == PlaybackState.STATE_PLAYING,
            p?.lastPositionUpdateTime ?: 0, now)
    }

    private fun clockSample(m: android.media.MediaMetadata, p: PlaybackState): LyricClockSample? {
        if (p.state !in setOf(PlaybackState.STATE_PLAYING, PlaybackState.STATE_PAUSED)) return null
        val duration = m.getLong("android.media.metadata.DURATION")
        val title = m.getString("android.media.metadata.TITLE").orEmpty()
        if (duration !in 1..86_400_000L || title.isBlank() || title.length > 511) return null
        val playing = p.state == PlaybackState.STATE_PLAYING
        if (selected == PACKAGES.first() && mangoClock?.changing(song(selected, m, p),
                android.os.SystemClock.elapsedRealtime()) == true) return null
        val position = progress(m, p, duration)
        if (position.position < 0 || playing && position.speed <= 0) return null
        val key = LyricClockSample.key(selected, epoch(selected), title,
            m.getString("android.media.metadata.ARTIST").orEmpty(),
            m.getString("android.media.metadata.ALBUM").orEmpty(), duration,
            p.activeQueueItemId, m.getLong("android.media.metadata.TRACK_NUMBER"))
        return LyricClockSample(key, position, duration, playing)
    }

    fun observeState(): StateSample {
        val controller = controllers[selected]
        val sample = controller?.playbackState
        val metadata = controller?.metadata
        // A wake triggers several state checks. Re-sending a full phone and
        // Watch state for every projected millisecond stalls the visible timer.
        // Keep the fresh payload for direct reads and every actual change.
        val observation = if (selected == PACKAGES.first() && metadata != null && sample != null) {
            sample.mangoTick()?.let { tick ->
                mangoClock?.observation(song(selected, metadata, sample), tick, android.os.SystemClock.elapsedRealtime())
            }
        } else null
        return StateSample(state(sample, metadata), observation?.position ?: sample?.position,
            observation?.updatedAt ?: sample?.lastPositionUpdateTime)
    }

    fun state(): JSONObject {
        val controller = controllers[selected]
        return state(controller?.playbackState, controller?.metadata)
    }

    private fun state(p: PlaybackState?, m: android.media.MediaMetadata?): JSONObject {
        val c = controllers[selected]
        val duration = (m?.getLong("android.media.metadata.DURATION") ?: 0).coerceAtLeast(0)
        val progress = progress(m, p, duration)
        val track = currentAppleTrack()
        val artKey = artwork.remember(selected, m?.getBitmap("android.media.metadata.ART") ?: m?.getBitmap("android.media.metadata.ALBUM_ART") ?: m?.description?.iconBitmap)
        val volume = outputVolume.state()
        val caps = capabilities(selected, volume)
        val steps = if (selected == PACKAGES.first() && c != null && p != null && MangoAdjacent.eligible(p.state)) {
            adjacentSteps(c, p, m, caps)
        } else {
            adjacent.clear()
            null
        }
        return JSONObject().put("source", selected).put("sourceEpoch", epoch(selected)).put("artworkKey", artKey ?: JSONObject.NULL)
            .put("lyricsKey", track?.key ?: JSONObject.NULL)
            .apply {
                val key = if (m != null && p != null) musicRequest(m, p)?.key else null
                lyricVersions.observe(key)
                lyricReads.observe(key)
                if (key != null) put("musicLyricsKey", key)
                if (m != null && p != null) clockSample(m, p)?.let { put("lyricsClockKey", it.key) }
                if (steps != null) put("mangoAdjacent", steps)
                if (selected == PACKAGES.last() && watchedAppleEpoch == epoch(selected)) {
                    val revision = appleQueue.current(epoch(selected))?.takeIf { caps.optBoolean("canReadQueue") }
                    put("appleQueueRevision", revision ?: JSONObject.NULL)
                    if (revision != null && p != null && p.activeQueueItemId >= 0 &&
                        (p.state == PlaybackState.STATE_PLAYING || p.state == PlaybackState.STATE_PAUSED)) {
                        put("appleQueueItem", p.activeQueueItemId.toString())
                    }
                }
                if (selected == PACKAGES.first() && caps.optBoolean("canPlayMangoQueue") &&
                    (p?.state == PlaybackState.STATE_PLAYING || p?.state == PlaybackState.STATE_PAUSED)) {
                    mangoTrack(m, p)?.let { current ->
                        MangoQueueSelection.marker(epoch(selected), current)?.let { key ->
                            put("mangoQueuePosition", current.ordinal)
                            put("mangoTrackKey", key)
                        }
                    }
                }
                if (usingUi(selected)) uiLibrary?.coveredRevision?.let { put("appleCoveredRevision", it) }
            }
            .put("title", m?.getString("android.media.metadata.TITLE") ?: "No active track")
            .put("artist", m?.getString("android.media.metadata.ARTIST") ?: "")
            .put("album", m?.getString("android.media.metadata.ALBUM") ?: "")
            .put("duration", duration).put("position", progress.position).put("playbackSpeed", progress.speed)
            .put("playing", p?.state == PlaybackState.STATE_PLAYING)
            .put("playbackState", p?.state ?: 0).put("capabilities", caps)
            .put("outputRevision", output.revision).put("volume", volume)
            .put("accessError", accessError ?: JSONObject.NULL)
    }
    fun select(pkg: String) {
        require(available(pkg)) { "MISSING_SOURCE" }
        if (selected != pkg) {
            watchedAppleEpoch = null
            selected = pkg
            selectionGeneration++
            localLyrics.clear()
            lyricVersions.clear()
            lyricReads.observe(null)
            adjacent.clear()
            PACKAGES.forEach(nativePages::invalidate)
            uiLibrary?.invalidateLibrary()
            mangoUiLibrary?.invalidateLibrary()
        }
        changed()
    }
    /** Bind panel navigation and temporary lyrics to the same live public session. */
    fun currentAppleTrack(): AppleLyrics.Track? {
        val pkg = selected
        if (pkg != PACKAGES.last() || !available(pkg) || !usingUi(pkg) || accessError != null || closed ||
            uiLibrary?.supportsAppleSections != true || !uiLibrary.ready) return null
        val controller = controllers[pkg] ?: return null
        val playback = controller.playbackState ?: return null
        if (playback.state !in setOf(PlaybackState.STATE_PLAYING, PlaybackState.STATE_PAUSED)) return null
        val metadata = controller.metadata ?: return null
        return AppleLyrics.track(epoch(pkg), metadata.getString("android.media.metadata.TITLE").orEmpty(),
            metadata.getString("android.media.metadata.ARTIST").orEmpty(),
            metadata.getString("android.media.metadata.ALBUM").orEmpty(),
            metadata.getLong("android.media.metadata.DURATION"), playback.activeQueueItemId)
    }
    private fun song(pkg: String, m: android.media.MediaMetadata, p: PlaybackState): MusicLyrics.Song {
        fun tag(field: String) = m.getString("android.media.metadata.$field").orEmpty()
        return MusicLyrics.Song(epoch(pkg), tag("TITLE"), tag("ARTIST"), tag("ALBUM"),
            m.getLong("android.media.metadata.DURATION"), p.activeQueueItemId,
            m.getLong("android.media.metadata.TRACK_NUMBER"))
    }
    private fun mangoSong(): MusicLyrics.Song? {
        val pkg = PACKAGES.first()
        val controller = controllers[pkg] ?: return null
        return song(pkg, controller.metadata ?: return null, controller.playbackState ?: return null)
    }

    // A Music lookup works from session metadata with the display off. The
    // Apple accessibility panel has its own key and cannot answer this request.
    private fun musicRequest(m: android.media.MediaMetadata, p: PlaybackState): MusicLyrics.Binding? {
        if (closed || accessError != null || !storage.active || !music.available || !available(selected) ||
            (p.state != PlaybackState.STATE_PLAYING && p.state != PlaybackState.STATE_PAUSED)) return null
        val current = song(selected, m, p)
        if (selected == PACKAGES.first()) {
            val now = android.os.SystemClock.elapsedRealtime()
            if (mangoClock?.changing(current, now) == true) return null
            return localLyrics.request(selected, current, p.state == PlaybackState.STATE_PLAYING, now)
        }
        return MusicLyrics.lookupKey(selected, current)?.let { MusicLyrics.Binding(null, current, it) }
    }
    private fun currentMusicLyrics(): MusicLyrics.Binding? {
        val controller = controllers[selected] ?: return null
        return musicRequest(controller.metadata ?: return null, controller.playbackState ?: return null)
    }

    fun lyrics(key: String, authorized: () -> Boolean, musicFile: Boolean = false,
               version: String? = null, owner: AuthorizationSession.Lease? = null,
               done: (JSONObject?, String?) -> Unit) {
        if (version != null && (!musicFile || owner == null || !MusicLyricVersions.validRequest(version)))
            return done(null, "INVALID_ARGUMENT")
        if (musicFile) {
            val binding = currentMusicLyrics()?.takeIf { it.key == key } ?: return done(null, "EXPIRED_ITEM")
            val generation = selectionGeneration
            val current = { authorized() && generation == selectionGeneration && currentMusicLyrics() == binding }
            if (version == "list") {
                lyricVersions.clear(checkNotNull(owner))
                return music.versions(binding.song, selected == PACKAGES.first(), current) { matches, issue ->
                    if (!current()) done(null, "EXPIRED_ITEM")
                    else if (matches == null || issue != null) done(null, issue ?: "LYRICS_UNAVAILABLE")
                    else done(lyricVersions.offer(checkNotNull(owner), binding,
                        android.os.SystemClock.elapsedRealtime(), matches), null)
                }
            }
            fun choice() = if (version == null) null else lyricVersions.selected(checkNotNull(owner),
                binding, version, android.os.SystemClock.elapsedRealtime())
            val selectedFile = if (version == null) binding else {
                val file = choice() ?: return done(null, "EXPIRED_ITEM")
                binding.copy(file = file, albumAnchor = null)
            }
            val valid = { current() && (version == null || choice() == selectedFile.file) }
            fun reply(text: String?, issue: String?) {
                if (!valid()) done(null, "EXPIRED_ITEM")
                else if (text == null || issue != null) done(null, issue ?: "LYRICS_UNAVAILABLE")
                else {
                    val data = JSONObject().put("key", key).put("text", text)
                        .put("format", "music-lrc").put("excerpt", false)
                    if (version != null) data.put("version", version)
                    if (data.toString().toByteArray().size > 60000) done(null, "LYRICS_UNAVAILABLE")
                    else done(data, null)
                }
            }
            // Only the automatic Music lookup is identical across controllers.
            // A chosen version is private to the lease that received its list.
            val standalone = selected == PACKAGES.last() && version == null
            if (version == null && owner != null) {
                lyricReads.read(binding, standalone, owner, current, ::reply)
            } else {
                music.lyrics(selectedFile, valid, explicitChoice = version != null,
                    allowStandalone = standalone, ::reply)
            }
            return
        }
        val ui = uiLibrary ?: return done(null, "UNSUPPORTED_CAPABILITY")
        val track = currentAppleTrack()?.takeIf { it.key == key } ?: return done(null, "EXPIRED_ITEM")
        val generation = selectionGeneration
        val deadline = android.os.SystemClock.elapsedRealtime() + 9200
        val current = {
            authorized() && generation == selectionGeneration && android.os.SystemClock.elapsedRealtime() < deadline &&
                runCatching { currentAppleTrack() == track }.getOrDefault(false)
        }
        if (!current()) return done(null, "EXPIRED_ITEM")
        ui.lyrics(track, current) { text, issue ->
            if (!current()) done(null, "EXPIRED_ITEM")
            else if (text == null || issue != null) done(null, issue ?: "LYRICS_UNAVAILABLE")
            else done(JSONObject().put("key", key).put("text", text.text)
                .put("credits", text.credit).put("excerpt", text.excerpt), null)
        }
    }
    fun observedSources(): JSONArray = JSONArray().apply { controllers.forEach { (pkg, c) ->
        put(JSONObject().put("source", pkg).put("sourceEpoch", epoch(pkg))
            .put("title", c.metadata?.getString("android.media.metadata.TITLE") ?: "")
            .put("playbackState", c.playbackState?.state ?: PlaybackState.STATE_NONE)
            .put("playing", c.playbackState?.state == PlaybackState.STATE_PLAYING))
    } }
    /** Public browser metadata only, for local developer diagnostics; never reads a file. */
    fun nativeItemEvidence(id: String): JSONObject {
        require(selected == PACKAGES[0]) { "WRONG_SOURCE" }
        val item = items[selected]?.get(id) ?: error("EXPIRED_ITEM")
        val description = item.description
        return JSONObject().put("id", item.mediaId).put("title", description.title?.toString())
            .put("subtitle", description.subtitle?.toString())
            .put("mediaUri", description.mediaUri?.toString() ?: JSONObject.NULL)
            .put("extraKeys", JSONArray(description.extras?.keySet()?.sorted()?.take(50) ?: emptyList<String>()))
            .put("note", "Source-provided public description; no filesystem or private app storage read")
    }
    fun getArtwork(key: String): JSONObject {
        require(key == state().optString("artworkKey")) { "EXPIRED_ITEM" }
        val bytes = artwork.get(key) ?: error("EXPIRED_ITEM")
        return JSONObject().put("key", key).put("mime", "image/jpeg").put("base64", android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP))
    }
    private fun fingerprint(item: MediaBrowser.MediaItem): String {
        val description = item.description
        return NativeItemFingerprint.of(item.mediaId, item.flags, description.title?.toString(),
            description.subtitle?.toString(), description.description?.toString(), description.mediaUri?.toString())
    }
    fun playItem(args: JSONObject, stillAuthorized: () -> Boolean, refresh: ((JSONObject) -> Unit)? = null,
                 done: (String?) -> Unit) {
        output.protect(stillAuthorized, done) { valid, finish ->
            playOnCurrentOutput(args, valid, refresh?.let { publish ->
                { page -> if (valid()) publish(page) }
            }, finish)
        }
    }
    private fun playOnCurrentOutput(args: JSONObject, stillAuthorized: () -> Boolean,
                                    refresh: ((JSONObject) -> Unit)?, done: (String?) -> Unit) {
        if (!storage.active) { done("SOURCE_NOT_READY"); return }
        val pkg = selected
        val deadline = android.os.SystemClock.elapsedRealtime() + 10000
        if (pkg == PACKAGES.first() && args.optString("item").startsWith(MusicCatalog.FILE)) {
            playMusicFile(args, stillAuthorized, done)
            return
        }
        if (usingUi(pkg) || (pkg == PACKAGES[0] && args.optString("item").startsWith("mango-ui:"))) {
            val ui = (if (pkg == PACKAGES[0]) mangoUiLibrary else uiLibrary) ?: return done("UI_PERMISSION_REQUIRED")
            val id = args.optString("item"); val revision = args.optString("revision")
            val expected = epoch(pkg)
            val generation = selectionGeneration
            val allowed = {
                generation == selectionGeneration &&
                    playbackGuard(pkg, expected, stillAuthorized) == null
            }
            playbackGuard(pkg, expected, stillAuthorized)?.let { done(it); return }
            ui.prepareItem(id, revision, allowed) { screen ->
                if (screen != null) { done(screen); return@prepareItem }
                val invalid = ui.validatePlayable(id, revision)
                if (invalid != null) { done(invalid); return@prepareItem }
                preparePlayback(pkg, expected, allowed, deadline) { error ->
                    if (error != null) done(error)
                    else if (!allowed()) done("STALE_SOURCE")
                    else if (refresh != null && args.opt("renewPage") == true)
                        ui.playAndRefresh(id, revision, allowed, refresh, done)
                    else ui.play(id, revision, allowed, done)
                }
            }
            return
        }
        try {
            require(nativeSelectionSupported(pkg)) { "UNSUPPORTED_CAPABILITY" }
            require(args.getString("revision") == epoch(pkg)) { "STALE_LIBRARY" }
            val id = args.getString("item")
            val proof = proofs[pkg]?.get(id) ?: error("EXPIRED_ITEM")
            val expectedEpoch = epoch(pkg)
            browseAuthorized(proof.parent, proof.page, null, stillAuthorized) { data, browseError ->
                try {
                    require(browseError == null) { browseError ?: "SOURCE_TIMEOUT" }
                    require(selected == pkg && epoch(pkg) == expectedEpoch) { "STALE_SOURCE" }
                    val list = data?.getJSONArray("items") ?: error("EXPIRED_ITEM")
                    require((0 until list.length()).any { list.getJSONObject(it).getString("id") == id }) { "EXPIRED_ITEM" }
                    revisionGuard.validateSelection(proof.fingerprint, items[pkg]?.get(id)?.let(::fingerprint))
                    require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
                    require(nativeSelectionSupported(pkg)) { "UNSUPPORTED_CAPABILITY" }
                    preparePlayback(pkg, expectedEpoch, stillAuthorized, deadline) { handoffError ->
                        if (handoffError != null) done(handoffError)
                        else browseAuthorized(proof.parent, proof.page, null, stillAuthorized) { _, finalError ->
                            try {
                                require(finalError == null) { finalError ?: "SOURCE_TIMEOUT" }
                                require(android.os.SystemClock.elapsedRealtime() <= deadline) { "SOURCE_TIMEOUT" }
                                playbackGuard(pkg, expectedEpoch, stillAuthorized)?.let { error(it) }
                                revisionGuard.validateSelection(proof.fingerprint, items[pkg]?.get(id)?.let(::fingerprint))
                                dispatchNativeItem(pkg, expectedEpoch, args, deadline, stillAuthorized, done)
                            } catch (e: Exception) { done(e.message ?: "SOURCE_NOT_READY") }
                        }
                    }
                } catch (e: Exception) { done(e.message ?: "SOURCE_NOT_READY") }
            }
        } catch (e: Exception) { done(e.message ?: "SOURCE_NOT_READY") }
    }
    private fun playMusicFile(args: JSONObject, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        val ui = mangoUiLibrary ?: return done("UI_PERMISSION_REQUIRED")
        val pkg = PACKAGES.first()
        val expected = epoch(pkg)
        val generation = selectionGeneration
        val deadline = android.os.SystemClock.elapsedRealtime() + 26500
        val allowed = {
            playbackGuard(pkg, expected, stillAuthorized) == null && storage.active && music.available &&
                selectionGeneration == generation && android.os.SystemClock.elapsedRealtime() < deadline
        }
        if (!allowed()) return done("SOURCE_NOT_READY")
        val id = args.getString("item")
        val revision = args.getString("revision")
        fun recheck(checked: (String?) -> Unit) {
            try {
                music.resolve(expected, id, revision, allowed) { _, issue ->
                    if (issue != null) checked(issue)
                    else preparePlayback(pkg, expected, allowed, deadline, checked)
                }
            } catch (_: Exception) { checked("STALE_LIBRARY") }
        }
        music.resolve(expected, id, revision, allowed) { file, issue ->
            if (file == null) done(issue ?: "STALE_LIBRARY")
            else ui.prepareScreen(allowed) { screen ->
                if (screen != null) done(screen)
                else {
                    var previous: MusicLyrics.Song? = null
                    ui.playMusic(file.path, allowed, { ready ->
                        recheck { error ->
                            if (error == null) previous = mangoSong()
                            ready(error)
                        }
                    }) { error ->
                        if (error == null && allowed()) {
                            localLyrics.dispatched(file, expected, previous, android.os.SystemClock.elapsedRealtime())
                            changed()
                        }
                        done(error)
                    }
                }
            }
        }
    }
    private fun playbackGuard(pkg: String, expected: String, stillAuthorized: () -> Boolean): String? = when {
        closed || controllers[pkg] == null -> "SOURCE_NOT_READY"
        accessError != null -> "PERMISSION_REVOKED"
        !stillAuthorized() -> "AUTHORIZATION_DENIED"
        selected != pkg || epoch(pkg) != expected -> "STALE_SOURCE"
        else -> null
    }
    private fun preparePlayback(target: String, expected: String, stillAuthorized: () -> Boolean, deadline: Long = Long.MAX_VALUE, done: (String?) -> Unit) {
        PlaybackHandoff({ android.os.SystemClock.elapsedRealtime() }, { delay, task -> main.postDelayed(task, delay) }, {
            controllers.map { (pkg, c) ->
                val observation = when (c.playbackState?.state) {
                    PlaybackState.STATE_PAUSED -> HandoffPlayback.PAUSED
                    PlaybackState.STATE_NONE, PlaybackState.STATE_STOPPED -> HandoffPlayback.STOPPED
                    PlaybackState.STATE_PLAYING, PlaybackState.STATE_BUFFERING, PlaybackState.STATE_CONNECTING,
                    PlaybackState.STATE_FAST_FORWARDING, PlaybackState.STATE_REWINDING,
                    PlaybackState.STATE_SKIPPING_TO_NEXT, PlaybackState.STATE_SKIPPING_TO_PREVIOUS,
                    PlaybackState.STATE_SKIPPING_TO_QUEUE_ITEM -> HandoffPlayback.ACTIVE
                    else -> HandoffPlayback.UNKNOWN
                }
                HandoffSource(pkg, epoch(pkg), observation, capabilities(pkg).optBoolean("canPause"))
            }
        }, { previous ->
            require(epoch(previous.id) == previous.epoch) { "SOURCE_HANDOFF_FAILED" }
            val controller = controllers[previous.id] ?: error("SOURCE_HANDOFF_FAILED")
            controller.transportControls.pause()
        }).prepare(target, {
            if (android.os.SystemClock.elapsedRealtime() > deadline) "SOURCE_TIMEOUT"
            else playbackGuard(target, expected, stillAuthorized)
        }, done)
    }
    fun playQueueItem(args: JSONObject, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        if (args.has("mode")) {
            if (args.opt("mode") != MangoQueueSelection.MODE) return done("INVALID_ARGUMENT")
            playMangoQueue(args, adjacentSong = false, stillAuthorized, done)
            return
        }
        output.protect(stillAuthorized, done) { valid, finish -> playQueueOnCurrentOutput(args, valid, finish) }
    }
    private fun playQueueOnCurrentOutput(args: JSONObject, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        val pkg = selected; val expected = epoch(pkg)
        fun validate() {
            playbackGuard(pkg, expected, stillAuthorized)?.let { error(it) }
            require(capabilities(pkg).optBoolean("canPlayQueueItem")) { "UNSUPPORTED_CAPABILITY" }
            val queue = controllers[pkg]?.queue ?: error("SOURCE_NOT_READY")
            require(args.getString("revision") == queueRevision(queue)) { "STALE_LIBRARY" }
            val id = args.getLong("item")
            require(queue.count { it.queueId == id } == 1) { "EXPIRED_ITEM" }
        }
        try {
            validate()
            preparePlayback(pkg, expected, stillAuthorized) { handoffError ->
                if (handoffError != null) done(handoffError)
                else try { validate(); command("PLAY_QUEUE_ITEM", args); done(null) }
                catch (e: Exception) { done(e.message ?: "SOURCE_NOT_READY") }
            }
        } catch (e: Exception) { done(e.message ?: "SOURCE_NOT_READY") }
    }
    private fun mangoTrack(controller: MediaController, state: PlaybackState?) = mangoTrack(controller.metadata, state)
    private fun mangoTrack(metadata: android.media.MediaMetadata?, state: PlaybackState?): MangoResume.Track? {
        val ordinal = state?.activeQueueItemId?.takeIf { it in 1..QueuePages.MAX_ITEMS.toLong() } ?: return null
        metadata ?: return null
        fun tag(name: String) = metadata.getString("android.media.metadata.$name").orEmpty().trim()
        return MangoResume.Track(ordinal, tag("TITLE"), tag("ARTIST"), tag("ALBUM"))
            .takeIf { it.title.isNotEmpty() && it.artist.isNotEmpty() }
    }
    private fun android.media.session.MediaSession.QueueItem.mangoRow(): MangoResume.Row {
        val d = description
        return MangoResume.Row(queueId, d.mediaId, d.title?.toString(), d.subtitle?.toString(), d.description?.toString())
    }
    private fun mangoWindow(queue: List<android.media.session.MediaSession.QueueItem>?,
                            track: MangoResume.Track): MangoAdjacent.Window? {
        if (queue == null || queue.size !in 1..QueuePages.MAX_ITEMS) return null
        val i = track.ordinal.toInt() - 1
        val current = queue.getOrNull(i)?.mangoRow() ?: return null
        return MangoAdjacent.Window(queueRevision(queue), queue.size, queue.getOrNull(i - 1)?.mangoRow(),
            current, queue.getOrNull(i + 1)?.mangoRow())
    }
    private fun supportedMangoVersion(): Boolean {
        val app = context.packageManager.getPackageInfo(PACKAGES.first(), 0)
        return MangoNativePlaybackId.supports(app.versionName, app.longVersionCode)
    }
    private fun mangoQueueEnabled(native: Boolean = nativeSelectionSupported(PACKAGES.first()),
                                  playback: PlaybackState? = controllers[PACKAGES.first()]?.playbackState): Boolean {
        val pkg = PACKAGES.first()
        return native && playback != null && callbackGuard.canReadQueue(pkg) &&
            playback.actions and PlaybackState.ACTION_SKIP_TO_QUEUE_ITEM == 0L &&
            (playback.state == PlaybackState.STATE_PLAYING || MangoAdjacent.eligible(playback.state)) &&
            runCatching { supportedMangoVersion() }.getOrDefault(false)
    }
    private fun mangoQueue(queue: List<android.media.session.MediaSession.QueueItem>): MangoQueueSelection {
        require(queue.size <= QueuePages.MAX_ITEMS) { "QUEUE_LIMIT" }
        return MangoQueueSelection(epoch(PACKAGES.first()), queue.map { it.mangoRow() }) {
            queue[it].description.mediaUri?.toString()
        }
    }
    private fun adjacentSteps(c: MediaController, p: PlaybackState, m: android.media.MediaMetadata?, caps: JSONObject): JSONObject? {
        // No offer on other versions. On this version an empty record deliberately
        // disables both directions instead of exposing Mango's unreliable idle skip.
        try {
            if (!supportedMangoVersion()) { adjacent.clear(); return null }
            val track = mangoTrack(m, p)
            if (track != null && caps.optBoolean("canPlayNativeItem") && caps.optBoolean("canReadQueue")) {
                val origin = MangoAdjacent.Origin(epoch(selected), output.revision, track, p.lastPositionUpdateTime, p.state)
                return adjacent.offer(origin) { mangoWindow(c.queue, track) }
            }
        } catch (_: Exception) { /* A failed queue read must not break GET_STATE or Pause. */ }
        adjacent.clear()
        return JSONObject()
    }

    private fun otherSourceActive() = controllers.any { (pkg, c) ->
        pkg != selected && c.playbackState?.state !in setOf(
            PlaybackState.STATE_PAUSED, PlaybackState.STATE_STOPPED, PlaybackState.STATE_NONE)
    }

    /** A deliberate new play gesture, never an automatic follow-up to Next or Previous. */
    fun playAdjacent(args: JSONObject, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        playMangoQueue(args, adjacentSong = true, stillAuthorized, done)
    }
    private fun playMangoQueue(args: JSONObject, adjacentSong: Boolean, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        output.protect(stillAuthorized, done) { valid, finish ->
            val pkg = PACKAGES.first()
            val expected = epoch(pkg)
            val generation = selectionGeneration
            val deadline = android.os.SystemClock.elapsedRealtime() + 9000
            fun guard() = playbackGuard(pkg, expected, valid) ?: when {
                generation != selectionGeneration -> "STALE_SOURCE"
                !storage.active -> "SOURCE_NOT_READY"
                else -> null
            }
            fun validate(c: MediaController): MangoNativePlaybackId.Target {
                guard()?.let { error(it) }
                val state = c.playbackState
                if (!adjacentSong) {
                    require(mangoQueueEnabled(playback = state)) { "UNSUPPORTED_CAPABILITY" }
                    return mangoQueue(c.queue ?: error("SOURCE_NOT_READY")).target(args, output.revision)
                }
                require(state != null && MangoAdjacent.eligible(state.state)) { "STALE_SOURCE" }
                val action = when (args.opt("direction")) {
                    "previous" -> PlaybackState.ACTION_SKIP_TO_PREVIOUS
                    "next" -> PlaybackState.ACTION_SKIP_TO_NEXT
                    else -> error("INVALID_ARGUMENT")
                }
                require(state.actions and action != 0L && callbackGuard.canReadQueue(pkg) &&
                    nativeSelectionSupported(pkg) && supportedMangoVersion()) { "UNSUPPORTED_CAPABILITY" }
                val track = mangoTrack(c, state) ?: error("STALE_SOURCE")
                val origin = MangoAdjacent.Origin(expected, output.revision, track, state.lastPositionUpdateTime, state.state)
                return adjacent.check(args, origin) { mangoWindow(c.queue, track) } ?: error("STALE_SOURCE")
            }
            fun failed(e: Exception) {
                adjacent.clear()
                finish(e.message?.takeIf { it.matches(Regex("[A-Z_]{3,64}")) } ?: "SOURCE_NOT_READY")
            }
            fun start(c: MediaController, target: MangoNativePlaybackId.Target) {
                preparePlayback(pkg, expected, valid, deadline) { issue ->
                    if (issue != null) finish(issue)
                    else try {
                        require(validate(c) == target) { "STALE_SOURCE" }
                        adjacent.clear()
                        observeMango(c, target, deadline, {
                            guard() ?: if (otherSourceActive()) "OTHER_SOURCE_PLAYING" else null
                        }, finish)
                    } catch (e: Exception) { failed(e) }
                }
            }
            try {
                guard()?.let { error(it) }
                val c = controllers.getValue(pkg)
                val target = validate(c)
                if (MangoResume.stalled(c.playbackState?.state)) {
                    // A route stop or buffering can resolve without intervention.
                    // Never start a song if the origin changed as we waited.
                    PlayReadiness({ android.os.SystemClock.elapsedRealtime() }, { delay, task -> main.postDelayed(task, delay) })
                        .await(::guard, {
                            val p = c.playbackState
                            PlayReadiness.Sample(p?.state, mangoTrack(c, p), p?.lastPositionUpdateTime ?: 0L)
                        }) { stable, issue ->
                            if (issue != null) finish(issue)
                            else if (stable == null) finish("STALE_SOURCE")
                            else try {
                                require(validate(c) == target) { "STALE_SOURCE" }
                                start(c, target)
                            } catch (e: Exception) { failed(e) }
                        }
                } else start(c, target)
            } catch (e: Exception) { failed(e) }
        }
    }

    /** Only for local DUMP diagnostics, including inactive browser sessions. */
    fun mangoResumeDiagnostic(): JSONObject {
        val c = controllers[PACKAGES.first()] ?: error("SOURCE_NOT_READY")
        val track = mangoTrack(c, c.playbackState) ?: error("SOURCE_NOT_READY")
        val queue = c.queue ?: error("UNSUPPORTED_CAPABILITY")
        val row = queue.getOrNull(track.ordinal.toInt() - 1) ?: error("SOURCE_NOT_READY")
        val d = row.description
        return JSONObject().put("ordinal", track.ordinal).put("queueId", row.queueId)
            .put("queueSize", queue.size).put("mediaId", d.mediaId)
            .put("title", d.title).put("artist", d.subtitle).put("album", d.description)
            .put("target", currentMangoTarget(c, track)?.mediaId ?: JSONObject.NULL)
            .put("playbackDispatched", false)
    }
    private fun currentMangoTarget(c: MediaController, track: MangoResume.Track): MangoNativePlaybackId.Target? {
        if (!nativeSelectionSupported(PACKAGES.first())) return null
        val queue = c.queue ?: return null
        if (queue.size > QueuePages.MAX_ITEMS) return null
        val row = queue.getOrNull(track.ordinal.toInt() - 1) ?: return null
        val installed = context.packageManager.getPackageInfo(PACKAGES.first(), 0)
        return MangoResume.resolve(installed.versionName, installed.longVersionCode, track, row.mangoRow())
    }

    fun setPlaying(playing: Boolean, experimental: Boolean = false, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        val pkg = selected
        val expected = epoch(pkg)
        val route = output.changes
        val desired = if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED
        val diagnostic = JSONObject().put("requested", desired).put("route", route)
            .put("initial", controllers[pkg]?.playbackState?.state ?: -1).put("action", "none")
        lastPlayCheck = diagnostic
        var finished = false
        fun finish(error: String?) {
            if (finished) return
            finished = true
            diagnostic.put("result", error ?: "observed").put("final", controllers[pkg]?.playbackState?.state ?: -1)
            done(error)
            if (!closed) changed()
        }
        fun guard(): String? = playbackGuard(pkg, expected, stillAuthorized) ?:
            if (playing && route != output.changes) "OUTPUT_CHANGED" else null
        try {
            require(accessError == null) { "PERMISSION_REVOKED" }
            if (playing) refresh()
            guard()?.let { finish(it); return }
            val c = controllers.getValue(pkg)
            val deadline = android.os.SystemClock.elapsedRealtime() + 9000
            val initial = c.playbackState
            fun sample(): PlayReadiness.Sample {
                val state = c.playbackState
                return PlayReadiness.Sample(state?.state, mangoTrack(c, state), state?.lastPositionUpdateTime ?: 0L)
            }
            fun dispatch(restart: MangoResume.Track?, target: MangoNativePlaybackId.Target?) {
                try {
                    guard()?.let { error(it) }
                    val latest = c.playbackState
                    if (latest?.state == desired) { finish(null); return }
                    if (restart != null && target != null) {
                        require(latest?.state == initial?.state && latest?.lastPositionUpdateTime == initial?.lastPositionUpdateTime &&
                            mangoTrack(c, latest) == restart && currentMangoTarget(c, restart) == target) { "STALE_SOURCE" }
                        fun safe(): String? = guard() ?: when {
                            !storage.active -> "SOURCE_NOT_READY"
                            controllers.any { (other, session) -> other != pkg &&
                                session.playbackState?.state == PlaybackState.STATE_PLAYING } -> "OTHER_SOURCE_PLAYING"
                            else -> null
                        }
                        diagnostic.put("action", "restart-current")
                        observeMango(c, target, deadline, ::safe, ::finish)
                        return
                    }
                    require(latest?.state == PlaybackState.STATE_PLAYING || latest?.state == PlaybackState.STATE_PAUSED) { "SOURCE_NOT_READY" }
                    require(experimental || capabilities(pkg).optBoolean(if (playing) "canPlay" else "canPause")) { "UNSUPPORTED_CAPABILITY" }
                    // Mango's onPlay can toggle. Dispatch once from observed opposite state only.
                    diagnostic.put("action", if (playing) "play" else "pause")
                    if (playing) c.transportControls.play() else c.transportControls.pause()
                    val until = android.os.SystemClock.elapsedRealtime() + 3500
                    fun observe() {
                        val invalid = guard()
                        when {
                            invalid != null -> finish(invalid)
                            c.playbackState?.state == desired -> finish(null)
                            android.os.SystemClock.elapsedRealtime() >= until -> finish("SOURCE_TIMEOUT")
                            else -> main.postDelayed({ observe() }, 100)
                        }
                    }
                    main.postDelayed({ observe() }, 100)
                } catch (e: Exception) { finish(e.message ?: "SOURCE_NOT_READY") }
            }
            fun ready(restart: MangoResume.Track?, error: String?) {
                if (error != null) { finish(error); return }
                guard()?.let { finish(it); return }
                val current = c.playbackState?.state
                if (current == desired) { finish(null); return }
                if (restart == null && current != PlaybackState.STATE_PAUSED && current != PlaybackState.STATE_PLAYING) {
                    finish("SOURCE_NOT_READY"); return
                }
                val target = restart?.let { currentMangoTarget(c, it) }
                if (restart != null && target == null) { finish("SOURCE_NOT_READY"); return }
                if (!experimental && !capabilities(pkg).optBoolean(if (playing) "canPlay" else "canPause")) {
                    finish("UNSUPPORTED_CAPABILITY"); return
                }
                if (playing) preparePlayback(pkg, expected, { guard() == null }, deadline) { handoff ->
                    val issue = guard() ?: handoff
                    if (issue != null) finish(issue) else dispatch(restart, target)
                } else dispatch(null, null)
            }
            if (playing && pkg == PACKAGES.first() && MangoResume.stalled(initial?.state)) {
                PlayReadiness({ android.os.SystemClock.elapsedRealtime() }, { delay, task -> main.postDelayed(task, delay) })
                    .await(::guard, ::sample, ::ready)
            } else ready(null, null)
        } catch (e: Exception) { finish(e.message ?: "SOURCE_NOT_READY") }
    }
    private fun version(pkg: String) = runCatching { context.packageManager.getPackageInfo(pkg, 0).let { "${it.versionName}|${it.longVersionCode}|${android.os.Build.FINGERPRINT}" } }.getOrNull() ?: "missing"
    // Native item IDs must come from a connected browser and are revalidated there before play.
    // A session action bit alone must not keep assisted item selection enabled after UI loss.
    private fun nativeSelectionSupported(pkg: String) = storage.active && nativeLibrary(pkg) &&
        (supports(pkg, PlaybackState.ACTION_PLAY_FROM_MEDIA_ID) || verifiedPlayItem(pkg))
    private fun verifiedPlayItem(pkg: String): Boolean {
        if (pkg != PACKAGES[0]) return false
        val prefs = context.getSharedPreferences("source-verification", Context.MODE_PRIVATE)
        // Older confirmation used raw source IDs. It cannot prove the corrected
        // zero-based dispatch scheme; require a new explicit local listening check.
        if (prefs.getString("mangoNativeSelectionScheme", null) != MangoNativePlaybackId.SCHEME) return false
        val saved = prefs.getString("mangoPlayItemVersion", null) ?: return false
        val current = version(pkg)
        if (saved == current) return true
        // Migrate the first installed beta's user-confirmed record; never infer success from dispatch.
        val installedName = runCatching { context.packageManager.getPackageInfo(pkg, 0).versionName }.getOrNull()
        if (saved != installedName) return false
        return runCatching {
            val file = java.io.File(context.filesDir, "mango-playback-tests.jsonl")
            if (!file.isFile || file.length() > 1024 * 1024) return@runCatching false
            val proof = JSONObject(file.useLines { lines -> lines.lastOrNull() } ?: return@runCatching false)
            if (proof.optString("result") != "USER_CONFIRMED_AUDIBLE" || proof.optString("source") != pkg || proof.optString("version") != installedName || proof.optString("build") != android.os.Build.DISPLAY || proof.optString("device") != android.os.Build.MODEL) return@runCatching false
            prefs.edit().putString("mangoPlayItemVersion", current).commit()
        }.getOrDefault(false)
    }
    fun confirmMangoPlayItem(success: Boolean) {
        require(selected == PACKAGES[0]) { "WRONG_SOURCE" }
        val previous = nativeSelectionSupported(selected)
        check(context.getSharedPreferences("source-verification", Context.MODE_PRIVATE).edit().apply {
            if (success) {
                putString("mangoPlayItemVersion", version(selected))
                putString("mangoNativeSelectionScheme", MangoNativePlaybackId.SCHEME)
            } else {
                remove("mangoPlayItemVersion"); remove("mangoNativeSelectionScheme")
            }
        }.commit()) { "VERIFICATION_STORE_FAILED" }
        // Native clients clear visible/cached rows when sourceEpoch changes. Keep the
        // same-session parent proofs so the local test can refresh its current folder.
        if (previous != nativeSelectionSupported(selected)) epochs[selected] = UUID.randomUUID().toString()
        changed()
    }
    /** Local diagnostic experiment only. Does not imply playback or enable capability by itself. */
    fun experimentMangoPlayItem(itemId: String, revision: String) {
        require(selected == PACKAGES[0]) { "WRONG_SOURCE" }
        require(revision == epoch(selected)) { "STALE_LIBRARY" }
        val item = items[selected]?.get(itemId) ?: error("EXPIRED_ITEM")
        require(item.isPlayable) { "UNSUPPORTED_CAPABILITY" }
        val controller = controllers[selected] ?: error("SOURCE_NOT_READY")
        val other = try { manager.getActiveSessions(listener).firstOrNull { it.packageName != selected && it.playbackState?.state == PlaybackState.STATE_PLAYING } } catch (_: SecurityException) { error("PERMISSION_REVOKED") }
        check(other == null) { "Pause ${other?.packageName} on DX340 before the test." }
        controller.transportControls.playFromMediaId(mangoTarget(item).mediaId, null)
    }
    private fun mangoTarget(item: MediaBrowser.MediaItem): MangoNativePlaybackId.Target {
        val pkg = PACKAGES[0]
        val id = item.mediaId ?: error("EXPIRED_ITEM")
        val proof = proofs[pkg]?.get(id) ?: error("EXPIRED_ITEM")
        val installed = context.packageManager.getPackageInfo(pkg, 0)
        return MangoNativePlaybackId.target(installed.versionName, installed.longVersionCode,
            proof.parent, id, item.description.title?.toString() ?: "", item.description.subtitle?.toString())
    }
    private fun dispatchNativeItem(pkg: String, expected: String, args: JSONObject, deadline: Long,
                                   stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        require(nativeSelectionSupported(pkg)) { "UNSUPPORTED_CAPABILITY" }
        require(args.getString("revision") == expected) { "STALE_LIBRARY" }
        val item = items[pkg]?.get(args.getString("item")) ?: error("EXPIRED_ITEM")
        require(item.isPlayable) { "UNSUPPORTED_CAPABILITY" }
        val c = controllers[pkg] ?: error("SOURCE_NOT_READY")
        fun guard(): String? = playbackGuard(pkg, expected, stillAuthorized) ?: when {
            !storage.active -> "SOURCE_NOT_READY"
            controllers.any { (other, session) ->
                other != pkg && session.playbackState?.state == PlaybackState.STATE_PLAYING
            } -> "OTHER_SOURCE_PLAYING"
            else -> null
        }
        if (pkg != PACKAGES[0]) {
            guard()?.let { done(it); return }
            c.transportControls.playFromMediaId(item.mediaId, null)
            done(null)
            return
        }
        observeMango(c, mangoTarget(item), deadline, ::guard, done)
    }
    private fun observeMango(c: MediaController, target: MangoNativePlaybackId.Target, deadline: Long,
                             guard: () -> String?, done: (String?) -> Unit) {
        val observation = MangoPlaybackObservation(target,
            { android.os.SystemClock.elapsedRealtime() }, { delay, task -> main.postDelayed(task, delay) }) {
            val p = c.playbackState
            val metadata = c.metadata
            MangoPlaybackObservation.Sample(
                metadata?.getString("android.media.metadata.TITLE"),
                metadata?.getString("android.media.metadata.ARTIST"), p?.lastPositionUpdateTime ?: 0,
                p?.state == PlaybackState.STATE_PLAYING && p.playbackSpeed.isFinite() && p.playbackSpeed > 0,
                p?.state == PlaybackState.STATE_ERROR || p?.state == PlaybackState.STATE_STOPPED,
                p?.activeQueueItemId ?: -1
            )
        }
        observation.dispatch(deadline, guard, { c.transportControls.playFromMediaId(it, null) }, done)
    }
    fun command(op: String, args: JSONObject) {
        require(accessError == null) { "PERMISSION_REVOKED" }
        val c = controllers[selected] ?: error("SOURCE_NOT_READY")
        val controls = c.transportControls
        val cap = capabilities(selected)
        val key = when (op) {
            "NEXT" -> "canNext"; "PREVIOUS" -> "canPrevious"; "SEEK" -> "canSeek"
            "PLAY_QUEUE_ITEM" -> "canPlayQueueItem"
            else -> error("UNSUPPORTED_CAPABILITY")
        }
        require(cap.optBoolean(key)) { "UNSUPPORTED_CAPABILITY" }
        // Even a raw skip can start a paused player. Do not overlap another active source.
        require(!otherSourceActive()) { "OTHER_SOURCE_PLAYING" }
        when (op) {
            "NEXT" -> controls.skipToNext(); "PREVIOUS" -> controls.skipToPrevious()
            "SEEK" -> { val ms = args.getLong("position"); require(ms >= 0 && ms <= (c.metadata?.getLong("android.media.metadata.DURATION") ?: 0)) { "INVALID_ARGUMENT" }; controls.seekTo(ms) }
            "PLAY_QUEUE_ITEM" -> {
                val rows = c.queue ?: error("SOURCE_NOT_READY")
                require(args.getString("revision") == queueRevision(rows)) { "STALE_LIBRARY" }
                val id = args.getLong("item")
                require(rows.count { it.queueId == id } == 1) { "EXPIRED_ITEM" }
                controls.skipToQueueItem(id)
            }
        }
    }
    fun queue(): JSONArray = JSONArray().apply { controllers[selected]?.queue?.take(50)?.forEach { q ->
        put(JSONObject().put("id", q.queueId.toString()).put("title", q.description.title?.toString() ?: "Untitled"))
    } }
    private fun android.media.session.MediaSession.QueueItem.appleRow() = AppleQueue.Row(
        queueId, description.mediaId, description.mediaUri?.toString(), description.title?.toString(),
        description.subtitle?.toString(), description.description?.toString())

    private fun observeAppleQueue(rows: List<android.media.session.MediaSession.QueueItem>?) {
        val watched = watchedAppleEpoch ?: return
        if (watched != epoch(PACKAGES.last())) return
        // Use the existing callback/refresh payload. A state push must never
        // fetch the queue or hold on to parcelled descriptions or artwork.
        val items = rows.orEmpty()
        try { appleQueue.observe(watched, rows?.size) { items[it].appleRow() } }
        catch (_: RuntimeException) { /* observe cleared the old revision before reading rows. */ }
    }

    private fun queueRevision(queue: List<android.media.session.MediaSession.QueueItem>): String {
        if (selected == PACKAGES.last()) {
            return AppleQueue.revision(epoch(selected), queue.size) { queue[it].appleRow() }
        }
        val content = epoch(selected) + "\u0000" + queue.joinToString("\u0000") { "${it.queueId}:${it.description.mediaId}:${it.description.mediaUri}:${it.description.title}" }
        return java.security.MessageDigest.getInstance("SHA-256").digest(content.toByteArray()).joinToString("") { "%02x".format(it.toInt() and 255) }
    }
    fun queueState(args: JSONObject = JSONObject()): JSONObject {
        val queue = controllers[selected]?.queue ?: error("UNSUPPORTED_CAPABILITY")
        require(queue.size <= QueuePages.MAX_ITEMS) { "QUEUE_LIMIT" }
        if (selected == PACKAGES.first() && mangoQueueEnabled()) {
            val view = mangoQueue(queue)
            val entries = queue.mapIndexed { index, item ->
                QueuePages.Entry(item.queueId.toString(), item.description.title?.toString() ?: "Untitled", view.playable(index))
            }
            return QueuePages.render(entries, view.revision, args, view::marker)
        }
        val revision = if (selected == PACKAGES.last()) {
            val current = epoch(selected)
            val start = watchedAppleEpoch != current
            watchedAppleEpoch = current
            if (appleQueue.observe(current, queue.size) { queue[it].appleRow() } || start) changed()
            checkNotNull(appleQueue.current(current))
        } else queueRevision(queue)
        return QueuePages.render(queue.map { QueuePages.Entry(it.queueId.toString(), it.description.title?.toString() ?: "Untitled") }, revision, args)
    }
    fun browse(parent: String?, page: Int, expectedRevision: String? = null, done: (JSONObject?, String?) -> Unit) {
        browseAuthorized(parent, page, expectedRevision, { true }, done = done)
    }
    fun browseAuthorized(parent: String?, page: Int, expectedRevision: String?, stillAuthorized: () -> Boolean,
                         knownCovers: Set<String>? = null, gridReturn: Boolean = false, songQuery: String? = null,
                         done: (JSONObject?, String?) -> Unit) {
        require(page in 0..10000) { "INVALID_ARGUMENT" }
        val pkg = selected; val revision = epoch(pkg)
        val generation = selectionGeneration
        fun invalid(): String? = when {
            !stillAuthorized() -> "AUTHORIZATION_DENIED"
            closed -> "SOURCE_NOT_READY"
            !available(pkg) -> "MISSING_SOURCE"
            accessError != null -> "PERMISSION_REVOKED"
            selected != pkg || epoch(pkg) != revision || selectionGeneration != generation -> "STALE_LIBRARY"
            else -> null
        }
        val allowed = { invalid() == null }
        invalid()?.let { done(null, it); return }
        if (songQuery != null && !usingUi(pkg)) return done(null, "UNSUPPORTED_CAPABILITY")
        if (pkg == PACKAGES.first() && (parent?.startsWith("music:") == true || (parent == null && music.available && storage.active))) {
            if (!storage.active || !music.available) return done(null, "MUSIC_FOLDER_UNAVAILABLE")
            music.browse(revision, parent ?: MusicCatalog.ROOT, page, expectedRevision, allowed, done)
            return
        }
        if (usingUi(pkg)) {
            val ui = uiLibrary!!
            val waking = ui.wakeEnabled && ui.needsWake
            fun completed(data: JSONObject?, error: String?) {
                // Opening Apple Music after Android reclaimed it publishes its
                // first session mid-read. Discard every old ID. This is a
                // source change, even if the adapter's boolean lease failed.
                val problem = invalid()
                val restart = problem == "STALE_LIBRARY" && selected == pkg && generation == selectionGeneration &&
                    usingUi(pkg) && ui.supportsAppleSections && ui.ready && ui.wakeEnabled && storage.active &&
                    appleSessionStart.interrupted(parent, page, expectedRevision, revision, epoch(pkg),
                        generation, android.os.SystemClock.elapsedRealtime())
                if (waking && problem == null && error == null && data != null)
                    appleSessionStart.readAfterWake(revision)
                when {
                    restart -> done(null, "APPLE_SESSION_STARTED")
                    problem != null -> done(null, problem)
                    else -> done(data, error)
                }
            }
            val opening = appleSessionStart.takeOpening(parent, page, expectedRevision, revision, generation,
                android.os.SystemClock.elapsedRealtime())
            val onFirstReturn: (() -> Unit)? = if (opening && !waking && ui.wakeEnabled &&
                ui.supportsAppleSections && storage.active && ui.ready) {
                { if (allowed()) appleSessionStart.readAfterWake(revision) }
            } else null
            ui.browseApple(parent, page, expectedRevision, allowed, knownCovers?.takeIf { ui.coverPreviews },
                onFirstReturn, gridReturn && ui.wakeEnabled && ui.supportsAppleSections, songQuery, ::completed)
            return
        }
        if (pkg == PACKAGES[0] && parent?.startsWith("mango-ui:") == true) {
            val ui = mangoUiLibrary ?: return done(null, "UI_PERMISSION_REQUIRED")
            ui.browse(if (parent == MANGO_UI_ROOT) null else parent, page, expectedRevision, allowed, done); return
        }
        val nativeRoot = pkg == PACKAGES[0] && parent == MANGO_NATIVE_ROOT
        require(nativeRoot || expectedRevision == null || expectedRevision == revision) { "STALE_LIBRARY" }
        val browser = browsers[pkg]?.takeIf { it.isConnected } ?: return done(null, "BROWSE_UNAVAILABLE")
        val target = if (nativeRoot) browser.root else parent ?: browser.root
        if (target != browser.root && items[pkg]?.get(target)?.isBrowsable != true) return done(null, "EXPIRED_ITEM")
        // A root refresh always queries the source and drops old presentation pages.
        // Playback revalidation deliberately passes no revision, bypassing this cache twice.
        if (target == browser.root && (nativeRoot || expectedRevision == null)) nativePages.invalidate(pkg)
        val cacheKey = LibraryIndex.Key(pkg, "$revision|${version(pkg)}", target, page)
        fun render(rows: List<NativeBrowsePageCache.Row>, nextPage: Int?, cached: Boolean, ageMs: Long = 0): JSONObject {
            val result = JSONArray()
            val nativeSelection = nativeSelectionSupported(pkg)
            if (pkg == PACKAGES.first() && target == browser.root && page == 0 && music.available && storage.active) {
                result.put(JSONObject().put("id", MusicCatalog.ROOT).put("title", "Music")
                    .put("subtitle", "Internal storage").put("browsable", true).put("playable", false))
            }
            if (pkg == PACKAGES[0] && target == browser.root && page == 0 && mangoUiLibrary?.enabled == true) {
                result.put(JSONObject().put("id", MANGO_UI_ROOT).put("title", "Local folders · assisted")
                    .put("subtitle", mangoUiLibrary.explanation).put("browsable", mangoUiLibrary.ready).put("playable", false).put("uiAssisted", true))
                result.put(JSONObject().put("id", MANGO_PLAYLIST_UI_ROOT).put("title", "Playlists · assisted")
                    .put("subtitle", mangoUiLibrary.explanation).put("browsable", mangoUiLibrary.ready).put("playable", false).put("uiAssisted", true))
            }
            rows.forEach { row ->
                result.put(JSONObject().put("id", row.id).put("title", row.title).put("subtitle", row.subtitle)
                    .put("browsable", row.browsable).put("playable", row.playable && nativeSelection)
                    .put("nativeTestable", pkg == PACKAGES[0] && row.playable))
            }
            return JSONObject().put("continuous", true).put("parent", target).put("revision", revision).put("page", page)
                .put("nextPage", nextPage ?: JSONObject.NULL).put("items", result)
                .put("cached", cached).put("cacheAgeMs", ageMs)
        }
        val cached = nativePages.read(cacheKey, expectedRevision == revision && target != browser.root) { row ->
            val proof = proofs[pkg]?.get(row.id)
            proof?.parent == target && proof.page == page && proof.fingerprint == row.fingerprint &&
                items[pkg]?.get(row.id)?.let(::fingerprint) == row.fingerprint
        }
        if (cached != null) {
            invalid()?.let { done(null, it); return }
            done(render(cached.rows, cached.nextPage, true, android.os.SystemClock.elapsedRealtime() - cached.observedAt), null)
            return
        }
        val options = Bundle().apply { putInt(MediaBrowser.EXTRA_PAGE, page); putInt(MediaBrowser.EXTRA_PAGE_SIZE, 25) }
        lateinit var cb: MediaBrowser.SubscriptionCallback
        lateinit var request: SourceRequest<JSONObject>
        request = SourceRequest({ invalid() ?: if (browsers[pkg] !== browser || !browser.isConnected) "BROWSE_UNAVAILABLE" else null }, {
            browseRequests.remove(request)
            // A disconnect may race unsubscribe; completion must still reach the caller.
            runCatching { if (browser.isConnected) browser.unsubscribe(target, cb) }
        }, done)
        fun finish(value: JSONObject?, error: String?) {
            request.finish(value, error)
        }
        cb = object : MediaBrowser.SubscriptionCallback() {
            override fun onChildrenLoaded(parentId: String, children: MutableList<MediaBrowser.MediaItem>, opts: Bundle) = loaded(children)
            override fun onChildrenLoaded(parentId: String, children: MutableList<MediaBrowser.MediaItem>) = loaded(children)
            private fun loaded(children: List<MediaBrowser.MediaItem>) {
                if (!request.check()) return
                if (children.size > 10000) { finish(null, "SOURCE_LIBRARY_LIMIT"); return }
                // Legacy services may ignore paging options. Paginate their bounded result on DX340.
                val visible = if (children.size > 25) children.drop(page * 25).take(25) else children
                val rows = visible.mapNotNull { item ->
                    val id = item.mediaId ?: return@mapNotNull null
                    if (id.toByteArray(Charsets.UTF_8).size > 512) { finish(null, "SOURCE_ID_TOO_LARGE"); return }
                    NativeBrowsePageCache.Row(id, item.description.title?.toString()?.take(128) ?: "Untitled",
                        item.description.subtitle?.toString()?.take(64) ?: "", item.isBrowsable, item.isPlayable, fingerprint(item))
                }
                if (rows.map { it.id }.distinct().size != rows.size) { finish(null, "SOURCE_ID_AMBIGUOUS"); return }
                if (revisionGuard.update("$pkg\u0000$target\u0000$page", visible.associate { (it.mediaId ?: "") to fingerprint(it) })) {
                    epochs[pkg] = UUID.randomUUID().toString(); items.remove(pkg); proofs.remove(pkg); nativePages.invalidate(pkg); changed()
                    finish(null, "STALE_LIBRARY"); return
                }
                val known = items.getOrPut(pkg) { linkedMapOf() }
                val knownProofs = proofs.getOrPut(pkg) { linkedMapOf() }
                visible.forEach { item ->
                    val id = item.mediaId ?: return@forEach
                    if (known.size >= 10000 && !known.containsKey(id)) { val oldest = known.keys.first(); known.remove(oldest); knownProofs.remove(oldest) }
                    known[id] = item
                    knownProofs[id] = ItemProof(target, page, fingerprint(item))
                }
                val nextPage = if ((children.size > 25 && (page + 1) * 25 < children.size) || children.size == 25) page + 1 else null
                nativePages.remember(cacheKey, rows, nextPage)
                finish(render(rows, nextPage, false), null)
            }
            override fun onError(parentId: String) = finish(null, "BROWSE_DENIED")
            override fun onError(parentId: String, options: Bundle) = finish(null, "BROWSE_DENIED")
        }
        browseRequests.add(request)
        try { browser.subscribe(target, options, cb) }
        catch (_: Exception) { finish(null, "BROWSE_UNAVAILABLE"); return }
        main.postDelayed({ finish(null, "SOURCE_TIMEOUT") }, 8000)
    }
    fun diagnostic(): JSONObject = JSONObject().put("device", android.os.Build.MODEL).put("os", android.os.Build.VERSION.RELEASE)
        .put("outputChanges", output.changes).put("lastPlayCheck", lastPlayCheck)
        .put("build", android.os.Build.DISPLAY).put("sources", sources()).put("state", state()).put("storage", storageDiagnostic()).put("reportedAudioManager", runCatching {
            val audio = context.getSystemService(android.media.AudioManager::class.java)
            JSONObject().put("musicMin", audio.getStreamMinVolume(android.media.AudioManager.STREAM_MUSIC))
                .put("musicMax", audio.getStreamMaxVolume(android.media.AudioManager.STREAM_MUSIC)).put("musicCurrent", audio.getStreamVolume(android.media.AudioManager.STREAM_MUSIC))
                .put("fixedVolume", audio.isVolumeFixed).put("musicActive", audio.isMusicActive)
                .put("note", "Reported API values only; actual AMP15 output mapping is not verified")
        }.getOrElse { JSONObject().put("error", it.javaClass.simpleName) })
}
