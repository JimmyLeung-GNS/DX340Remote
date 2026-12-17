package org.dx340.remote.host

import android.accessibilityservice.AccessibilityService
import android.os.Build
import android.graphics.Rect
import android.os.Handler
import android.os.SystemClock
import org.dx340.remote.sources.LibraryViewport
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.AppleLyrics
import org.dx340.remote.sources.UiWindow
import org.dx340.remote.sources.UiWindowGuard
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiPostDispatchCheck
import org.dx340.remote.sources.AppleRootNavigation
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** Opt-in Apple Music UI actions. No coordinate input, account screens or private files.
 * Back is limited to an expanded Now Playing panel opened by this lyrics request. */
class AppleMusicAccessibilityService : AccessibilityService() {
    companion object {
        var instance: AppleMusicAccessibilityService? = null; private set
        private const val PREFETCH = AccessibilityNodeInfo.FLAG_PREFETCH_DESCENDANTS_DEPTH_FIRST or AccessibilityNodeInfo.FLAG_PREFETCH_UNINTERRUPTIBLE
        const val PACKAGE = "com.apple.android.music"
    }
    private val main = Handler(Looper.getMainLooper())
    private var offlineContext = false
    private var busy = false
    private var cancelOperation: ((String) -> Unit)? = null
    private var last: Frame? = null
    private var scrollReport: LibraryViewport.Range? = null
    private var eventPending = false
    private var lastReadiness = "not-bound"
    private var lastValidation: JSONObject? = null
    private var lastActionFailure: JSONObject? = null
    private var renewalState = "idle"
    private var renewalRedraws = 0
    private var renewalLayout = "none"
    private var lastPreviews = JSONObject()
    private var lastReadMs = 0L
    private var rootSettlingWaits = 0
    private var rootNavigationWaits = 0
    private data class Tree(val window: Int, val nodes: List<UiNode>, val bounds: Map<String, Rect>,
                            val trackText: Map<String, String>)
    private data class Action(val path: String, val kind: String, val signature: String)
    private data class Frame(val revision: String, val window: Int, val parsed: ParsedAppleUi, val actions: Map<String, Action>,
                             val collection: String, val positions: Map<String, Int>)
    override fun onServiceConnected() { instance = this; notifyHost(true) }
    override fun onUnbind(intent: android.content.Intent?): Boolean { instance = null; cancelOperation?.invoke("UI_PERMISSION_REQUIRED"); main.removeCallbacksAndMessages(null); last = null; notifyHost(true); return super.onUnbind(intent) }
    override fun onInterrupt() { last = null; offlineContext = false; cancelOperation?.invoke("UI_ACTION_INTERRUPTED"); notifyHost(true) }
    fun invalidateLibrary() { last = null; offlineContext = false; cancelOperation?.invoke("STALE_LIBRARY") }
    fun libraryDiagnostic() = JSONObject().put("hasFrame", last != null).put("busy", busy)
        .put("offlineContext", offlineContext).put("renewal", renewalState).put("lastReadMs", lastReadMs)
        .put("renewalRedraws", renewalRedraws).put("renewalLayout", renewalLayout).put("previews", lastPreviews)
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType == AccessibilityEvent.TYPE_VIEW_SCROLLED && event.packageName?.toString() == PACKAGE) {
            scrollReport = LibraryViewport.Range(event.windowId, event.source?.viewIdResourceName.orEmpty(),
                event.fromIndex, event.toIndex, event.itemCount, event.eventTime)
        }
        if (!eventPending) { eventPending = true; main.postDelayed({ eventPending = false; notifyHost() }, 500) }
    }
    private fun notifyHost(force: Boolean = false) {
        val current = readiness() ?: "ready"
        if (force || current != lastReadiness) { lastReadiness = current; HostService.instance?.sources?.externalStateChanged() }
    }
    fun readiness(): String? {
        if (!getSharedPreferences("apple-ui", MODE_PRIVATE).getBoolean("enabled", false)) return "UI_MODE_DISABLED"
        AssistedSource.APPLE.installationIssue(this)?.let { return it }
        return if (LibraryWake.awake(this)) null else "UI_SCREEN_UNLOCK_REQUIRED"
    }
    private fun tree(readLyrics: Boolean = false): Tree {
        readiness()?.let { error(it) }
        val started = SystemClock.elapsedRealtime()
        // The Android 13 framework can lose the prefetched root during a Compose
        // redraw. Never treat a partial tree as permission to act.
        return try { readWindow(readLyrics) } catch (_: NullPointerException) {
            error("UI_TREE_CHANGED")
        } finally {
            lastReadMs = SystemClock.elapsedRealtime() - started
        }
    }
    private fun readWindow(readLyrics: Boolean): Tree {
        val root = (if (Build.VERSION.SDK_INT >= 33) getRootInActiveWindow(PREFETCH) else rootInActiveWindow) ?: error("UI_FOREGROUND_REQUIRED")
        require(root.packageName?.toString() == PACKAGE) { "UI_FOREGROUND_REQUIRED" }
        val nodes = mutableListOf<UiNode>()
        val bounds = mutableMapOf<String, Rect>()
        val trackText = mutableMapOf<String, String>()
        val pending = ArrayDeque<Pair<AccessibilityNodeInfo, String>>(); pending.add(root to "0")
        while (pending.isNotEmpty()) {
            check(nodes.size < 400) { "UI_TREE_LIMIT" }
            val (node, path) = pending.removeFirst()
            if (node.packageName?.toString() != PACKAGE || node.isPassword || node.isEditable || !node.isVisibleToUser) continue
            val actions = node.actionList.map { it.id }
            bounds[path] = Rect().also(node::getBoundsInScreen)
            val lyric = node.viewIdResourceName == "$PACKAGE:id/song_lyrics_line" ||
                node.viewIdResourceName == "$PACKAGE:id/writers_credits_line"
            // Keep lyric text out of ordinary trees, signatures and debug snapshots.
            if (readLyrics && lyric && trackText.size < 100) {
                val value = node.text
                if (value != null && value.length in 1..16000) trackText[path] = value.toString()
            }
            nodes.add(UiNode(path, path.substringBeforeLast('.', "").takeIf { it.isNotEmpty() }, node.viewIdResourceName ?: "",
                if (lyric) "" else node.text?.toString()?.take(512) ?: "",
                if (lyric) "" else node.contentDescription?.toString()?.take(256) ?: "", node.className?.toString() ?: "",
                node.isClickable, node.isSelected, AccessibilityNodeInfo.ACTION_SCROLL_FORWARD in actions,
                AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD in actions, node.isEnabled,
                row = node.collectionItemInfo?.rowIndex ?: -1, column = node.collectionItemInfo?.columnIndex ?: -1,
                count = node.collectionInfo?.rowCount ?: -1))
            require(path.count { it == '.' } <= 32 && node.childCount <= 100) { "UI_TREE_LIMIT" }
            for (i in 0 until node.childCount) {
                val child = try { if (Build.VERSION.SDK_INT >= 33) node.getChild(i, PREFETCH) else node.getChild(i) }
                    catch (_: IndexOutOfBoundsException) { error("UI_TREE_CHANGED") }
                child?.let { pending.add(it to "$path.$i") }
            }
        }
        return Tree(root.windowId, nodes, bounds, trackText)
    }
    private fun signature(node: UiNode) = "${node.id}\u0000${node.text}\u0000${node.description}\u0000${node.className}"
    fun debugSnapshot(): JSONObject {
        val current = tree()
        return JSONObject().put("window", current.window).put("validation", lastValidation ?: JSONObject.NULL)
            .put("windows", JSONArray().apply { windows.forEach { w ->
                put(JSONObject().put("id", w.id).put("type", w.type).put("layer", w.layer)
                    .put("active", w.isActive).put("focus", w.isFocused)
                    .put("bounds", Rect().also(w::getBoundsInScreen).flattenToString()))
            } })
            .put("actionFailure", lastActionFailure ?: JSONObject.NULL).put("rootSettlingWaits", rootSettlingWaits)
            .put("rootNavigationWaits", rootNavigationWaits).put("nodes", JSONArray().apply { current.nodes.forEach { n ->
            put(JSONObject().put("path", n.path).put("bounds", current.bounds[n.path]?.flattenToString())
                .put("id", n.id).put("text", n.text).put("description", n.description)
                .put("class", n.className).put("clickable", n.clickable).put("selected", n.selected).put("forward", n.forward)
                .put("backward", n.backward).put("row", n.row).put("column", n.column)
                .put("count", n.count))
        } })
    }
    private fun perform(tree: Tree, path: String, kind: String, expectedSignature: String? = null) {
        val node = tree.nodes.firstOrNull { it.path == path } ?: error("STALE_LIBRARY")
        require(expectedSignature == null || expectedSignature == signature(node)) { "STALE_LIBRARY" }
        readiness()?.let { error(it) }
        var live = rootInActiveWindow ?: error("UI_FOREGROUND_REQUIRED")
        require(live.packageName?.toString() == PACKAGE && live.windowId == tree.window) { "STALE_LIBRARY" }
        for (index in path.split('.').drop(1)) live = live.getChild(index.toInt()) ?: error("STALE_LIBRARY")
        require(live.refresh() && live.isVisibleToUser && live.isEnabled && live.className?.toString() == node.className &&
            live.viewIdResourceName.orEmpty() == node.id && live.text?.toString().orEmpty().take(512) == node.text && live.contentDescription?.toString().orEmpty().take(256) == node.description) { "STALE_LIBRARY" }
        val action = when (kind) {
            "scroll" -> AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
            "previous" -> AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
            else -> AccessibilityNodeInfo.ACTION_CLICK
        }
        val accepted = live.performAction(action)
        if (!accepted) {
            // Bounded public-UI evidence for the debug receiver; never relax/replay an action.
            lastActionFailure = JSONObject().put("kind", kind).put("window", tree.window).put("path", path)
                .put("id", node.id).put("text", node.text).put("description", node.description)
                .put("selected", node.selected).put("clickable", node.clickable)
            error("UI_ACTION_FAILED")
        }
    }
    private fun frame(tree: Tree, continued: Frame? = null, since: Long = Long.MAX_VALUE): Frame {
        val parsed = AppleUiModel.parse(tree.nodes, offlineContext, continued?.parsed)
        if (continued != null) {
            require(!parsed.downloadedRoot && tree.window == continued.window &&
                parsed.title == continued.parsed.title && parsed.playlist == continued.parsed.playlist &&
                parsed.collectionSize == continued.parsed.collectionSize) { "STALE_LIBRARY" }
        }
        require(parsed.rows.size <= 50 && (parsed.downloadedRoot || parsed.identities.size == parsed.rows.size)) { "UI_TREE_LIMIT" }
        if (parsed.downloadedRoot) offlineContext = true
        // Issue a fresh nonce even if only the active-track indicator changed.
        val session = UUID.randomUUID().toString()
        val revision = "$session:${tree.window}:${parsed.fingerprint}"
        val actions = linkedMapOf<String, Action>()
        parsed.rows.take(50).forEachIndexed { i, row ->
            val raw = tree.nodes.first { it.path == row.path }
            actions["ui:$session:${parsed.fingerprint}:$i"] = Action(row.path, if (row.playable) "play" else if (row.browsable) "browse" else "disabled", signature(raw))
        }
        parsed.back?.let { path -> actions["ui:$session:${parsed.fingerprint}:back"] = Action(path, "back", signature(tree.nodes.first { it.path == path })) }
        if (!parsed.downloadedRoot) parsed.scroll?.let { path -> actions["ui:$session:${parsed.fingerprint}:scroll"] = Action(path, "scroll", signature(tree.nodes.first { it.path == path })) }
        parsed.previous?.let { path -> actions["ui:$session:${parsed.fingerprint}:previous"] = Action(path, "previous", signature(tree.nodes.first { it.path == path })) }
        val positions = if (since == Long.MAX_VALUE) continued?.positions.orEmpty()
            else scrollReport?.positions(tree.nodes, tree.window, since).orEmpty()
        return Frame(revision, tree.window, parsed, actions, continued?.collection ?: session, positions).also { last = it }
    }
    private fun result(frame: Frame, page: Int, end: Boolean = false): JSONObject {
        val entries = frame.actions.entries.filter { it.value.kind in setOf("play", "browse", "disabled") }
        val scroll = frame.actions.entries.firstOrNull { it.value.kind == "scroll" }?.key
        val previous = frame.actions.entries.firstOrNull { it.value.kind == "previous" }?.key
        val back = frame.actions.entries.firstOrNull { it.value.kind == "back" }?.key
        return JSONObject().put("uiAssisted", true).put("title", frame.parsed.title).put("revision", frame.revision).put("page", page)
            .put("continuous", !frame.parsed.downloadedRoot).put("collectionId", frame.collection)
            .put("previousId", previous ?: JSONObject.NULL)
            .put("parent", scroll ?: "ui:current").put("backId", back ?: JSONObject.NULL).put("nextPage", if (!end && scroll != null) page + 1 else JSONObject.NULL)
            .put("atEnd", end)
            .put("items", JSONArray().apply { entries.forEachIndexed { i, entry ->
                val row = frame.parsed.rows[i]
                put(JSONObject().put("id", entry.key).put("rowKey", LibraryViewport.key(row, frame.parsed.identities.getOrNull(i)))
                    .put("position", row.index ?: frame.positions[row.path] ?: JSONObject.NULL)
                    .put("title", row.title).put("subtitle", row.subtitle).put("playable", row.playable).put("browsable", row.browsable))
            } })
    }
    private data class Validated(val tree: Tree, val action: Action, val page: ParsedAppleUi)
    private fun validate(item: String, revision: String, kind: String? = null): Validated {
        val previous = last ?: error("STALE_LIBRARY")
        require(revision == previous.revision) { "STALE_LIBRARY" }
        val action = previous.actions[item] ?: error("EXPIRED_ITEM")
        require(kind == null || action.kind == kind) { "UNSUPPORTED_CAPABILITY" }
        val current = tree(); val parsed = AppleUiModel.parse(current.nodes, offlineContext, previous.parsed)
        // A metadata-only extension below an unchanged first album page
        // can supply a fresh scrolling context. Never accept old play IDs
        // across that change. The returned page gets a new nonce.
        val extended = action.kind == "scroll" && current.window == previous.window &&
            previous.parsed.canAdvanceGrowingAlbum(parsed)
        if (current.window != previous.window || (!extended && !previous.parsed.sameControls(parsed))) {
            fun details(window: Int, value: ParsedAppleUi) = JSONObject().put("window", window).put("title", value.title)
                .put("fingerprint", value.fingerprint).put("back", value.back).put("scroll", value.scroll)
                .put("elements", value.collectionSize)
                .put("rows", JSONArray().apply { value.rows.forEach { row -> put(JSONObject().put("path", row.path)
                    .put("title", row.title).put("subtitle", row.subtitle).put("playable", row.playable).put("browsable", row.browsable)) } })
            // Bounded public-UI metadata for the debug receiver; never used to relax validation.
            lastValidation = JSONObject().put("kind", kind ?: action.kind).put("actionPath", action.path)
                .put("previous", details(previous.window, previous.parsed)).put("current", details(current.window, parsed))
            error("STALE_LIBRARY")
        }
        val path = if (extended) action.path else previous.parsed.livePath(parsed, action.path)
        require(when (action.kind) {
            "back" -> path == parsed.back
            "previous" -> path == parsed.previous
            "scroll" -> path == parsed.scroll
            "browse" -> parsed.rows.any { it.path == path && it.browsable }
            "play" -> parsed.rows.any { it.path == path && it.playable }
            else -> false
        }) { "STALE_LIBRARY" }
        if (extended) last = previous.copy(parsed = parsed)
        return Validated(current, action.copy(path = path), parsed)
    }
    fun validatePlayable(item: String, revision: String): String? = try { validate(item, revision, "play"); null } catch (e: Exception) { e.message ?: "UI_UNEXPECTED_SCREEN" }
    fun play(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit,
             refresh: ((JSONObject) -> Unit)? = null) {
        if (busy) { done("UI_BUSY"); return }
        busy = true
        val original = last
        var observationFrame: ParsedAppleUi? = null
        renewalRedraws = 0
        renewalLayout = "none"
        renewalState = if (refresh == null) "not-requested" else "preparing"
        var finished = false
        fun complete(error: String?) {
            if (finished) return
            finished = true; busy = false; cancelOperation = null
            if (renewalState != "published") last = null
            done(error)
        }
        fun finish(error: String?, before: ParsedAppleUi? = null) {
            if (finished) return
            last = null
            // The click has already been issued. If the read-only proof fails,
            // leave all row actions expired. Never click again to refresh them.
            if (error != null || refresh == null || original == null || before == null || !stillAuthorized()) {
                if (error != null && renewalState == "preparing") renewalState = "post:$error"
                else if (error == null && refresh != null) renewalState = "authority-changed"
                complete(error)
                return
            }
            // The dialog check already read the whole album. Use its latest
            // matching sample for the first of two independent post-click
            // observations. Never reuse it to perform an action.
            val deadline = SystemClock.elapsedRealtime() + 4200
            val proof = ApplePageRenewal(before, original.window, deadline)
            cancelOperation = { complete(null) }
            var interruptedReads = 0
            fun check(previous: ParsedAppleUi?) {
                if (finished) return
                if (SystemClock.elapsedRealtime() > deadline || !stillAuthorized()) {
                    renewalState = if (SystemClock.elapsedRealtime() > deadline) "expired" else "authority-changed"
                    complete(null)
                    return
                }
                try {
                    val current = tree()
                    val parsed = AppleUiModel.parse(current.nodes, offlineContext, before)
                    val decision = proof.observe(previous, parsed, current.window,
                        stillAuthorized(), SystemClock.elapsedRealtime())
                    renewalState = decision.status
                    renewalRedraws = proof.redraws
                    renewalLayout = proof.layout
                    if (decision == ApplePageRenewal.Decision.READ_AGAIN) {
                        main.postDelayed({ check(parsed) }, 300)
                        return
                    }
                    if (decision != ApplePageRenewal.Decision.PUBLISH) { complete(null); return }
                    val renewed = result(frame(current, original), 0)
                    if (SystemClock.elapsedRealtime() > deadline || !stillAuthorized()) {
                        renewalState = if (SystemClock.elapsedRealtime() > deadline) "expired" else "authority-changed"
                        complete(null)
                        return
                    }
                    val rows = renewed.getJSONArray("items")
                    refresh(JSONObject().put("previousRevision", revision)
                        .put("revision", renewed.getString("revision"))
                        .put("parent", renewed.getString("parent"))
                        .put("backId", renewed.getString("backId"))
                        .put("previousId", renewed.opt("previousId"))
                        .put("itemIds", JSONArray().apply {
                            for (index in 0 until rows.length()) put(rows.getJSONObject(index).getString("id"))
                        }))
                    renewalState = "published"
                } catch (e: Exception) {
                    if (e.message == "UI_TREE_CHANGED" && interruptedReads++ < 2) {
                        main.postDelayed({ check(null) }, 150)
                        return
                    }
                    renewalState = "unavailable"
                }
                complete(null)
            }
            val sample = observationFrame
            if (sample != null) main.postDelayed({ check(sample) }, 200)
            else check(null)
        }
        try {
            // The last issued frame may still describe a playing song even
            // though the user paused it. Use the exact validated pre-click
            // layout as the baseline. Keep the issued revision and collection.
            val (current, action, before) = validate(item, revision, "play")
            require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
            perform(current, action.path, "play", action.signature)
            val observation = UiPostDispatchCheck({ android.os.SystemClock.elapsedRealtime() },
                { delay, task -> main.postDelayed(task, delay) },
                { if (stillAuthorized()) readiness() else "AUTHORIZATION_DENIED" },
                {
                    observationFrame = null
                    val read = tree()
                    val dialog = AppleUiModel.postDispatchFailure(read.nodes)
                    if (dialog != null) renewalState = "dialog"
                    else if (refresh != null && original?.window == read.window) {
                        observationFrame = runCatching {
                            AppleUiModel.parse(read.nodes, offlineContext, before)
                        }.getOrNull()?.takeIf(before::canRenew)
                    }
                    dialog
                }, { finish(it, before) })
            cancelOperation = observation::cancel
            observation.start()
        } catch (e: Exception) { finish(e.message ?: "UI_ACTION_FAILED") }
    }
    fun readLyrics(track: AppleLyrics.Track, current: () -> Boolean, done: (AppleLyrics.Display?, String?) -> Unit) {
        if (busy) return done(null, "UI_BUSY")
        busy = true
        fun focused(window: Int): Boolean {
            val views = windows
            return views.singleOrNull { it.id == window }?.isFocused == true &&
                UiWindowGuard.permits(window, views.map { UiWindow(it.id, it.type, it.layer, it.isActive, it.isFocused) })
        }
        fun fresh(view: AppleLyricsReader.View): Tree {
            val tree = tree()
            require(tree.window == view.window && focused(view.window) && current() &&
                AppleLyrics.inspect(tree.nodes, track) == view.panel && view.panel != null) { "EXPIRED_ITEM" }
            return tree
        }
        val operation = AppleLyricsReader(SystemClock::elapsedRealtime,
            { delay, task -> main.postDelayed(task, delay) }, current, {
                val tree = tree(readLyrics = true)
                require(focused(tree.window)) { "UI_ACTION_INTERRUPTED" }
                val panel = AppleLyrics.inspect(tree.nodes, track)
                AppleLyricsReader.View(tree.window, panel, panel?.let { AppleLyrics.display(it, tree.trackText) })
            }, {
                val intent = packageManager.getLaunchIntentForPackage(PACKAGE) ?: error("MISSING_SOURCE")
                startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
            }, { view, path ->
                val tree = fresh(view)
                val control = tree.nodes.single { it.path == path && it.clickable && it.enabled }
                perform(tree, path, "lyrics", signature(control))
            }, { view ->
                // No dismiss/collapse action is exposed by the 7.1 expanded player.
                // Only close the overlay this request itself opened, in this window.
                val tree = fresh(view)
                val root = rootInActiveWindow
                root?.windowId == tree.window && root.packageName?.toString() == PACKAGE &&
                    focused(tree.window) && current() && performGlobalAction(GLOBAL_ACTION_BACK)
            }) { text, error ->
                busy = false
                cancelOperation = null
                done(text, error)
            }
        cancelOperation = operation::cancel
        operation.start()
    }

    fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean,
               done: (JSONObject?, String?) -> Unit, known: Set<String>? = null) {
        if (busy) { done(null, "UI_BUSY"); return }
        busy = true
        var finished = false
        fun finish(value: JSONObject?, error: String?) { if (!finished) { finished = true; busy = false; cancelOperation = null; if (error != null) last = null; done(value, error) } }
        cancelOperation = { finish(null, it) }
        val section = parent?.takeIf { it.startsWith("apple-downloads:") }?.substringAfter(':')
        val deadline = SystemClock.elapsedRealtime() + if (section == null) 6000 else 7900
        var continued: Frame? = null
        var started = SystemClock.uptimeMillis()
        fun send(read: Tree, value: Frame, end: Boolean = false) {
            require(stillAuthorized() && last === value) { "STALE_LIBRARY" }
            val payload = result(value, page, end)
            val parsed = value.parsed
            val librarySection = parsed.title.takeIf { name ->
                name in setOf("Playlists", "Artists", "Albums", "Songs") && read.nodes.any {
                    it.id == "$PACKAGE:id/library_details_list" } &&
                    read.nodes.any { it.id == "$PACKAGE:id/toolbar_title" && it.text == name }
            }
            if (section != null) require(librarySection == section) { "UI_UNEXPECTED_SCREEN" }
            if (librarySection != null) payload.put("appleSection", librarySection)
            val layout = when {
                parsed.downloadedRoot -> "downloaded"
                librarySection == "Playlists" -> "playlists"
                librarySection == "Artists" -> "artists"
                read.nodes.any { it.className == "android.widget.GridView" && it.id == "$PACKAGE:id/library_details_list" } -> "albums"
                parsed.rows.any { it.playable } && parsed.rows.none { it.browsable } -> "tracks"
                else -> "list"
            }
            payload.put("appleLayout", layout)
            if (layout == "tracks" && parsed.collectionSize != null && !parsed.playlist) {
                payload.put("albumTracks", true)
                parsed.trackNumbers.forEachIndexed { i, number ->
                    number?.toIntOrNull()?.let { payload.getJSONArray("items").getJSONObject(i).put("trackNumber", it) }
                }
            }
            val plan = if (known != null && !end && !parsed.downloadedRoot) runCatching {
                AppleCovers.plan(this, read.window, parsed, read.nodes, read.bounds)
            }.getOrNull().orEmpty() else emptyList()
            // Counts only for the local developer diagnostic. Never persist
            // cover pixels, keys, names or contents of a phone cache.
            lastPreviews = JSONObject().put("requested", known != null).put("known", known?.size ?: 0)
                .put("planned", plan.size).put("status", "skipped")
            if (plan.isEmpty() || known == null) { finish(payload, null); return }
            val timeout = Runnable {
                if (!finished) {
                    lastPreviews.put("status", "timeout")
                    if (stillAuthorized() && last === value) finish(payload, null) else finish(null, "STALE_LIBRARY")
                }
            }
            main.postDelayed(timeout, 1100)
            AppleCovers.capture(this, read.window, plan, payload, known, {
                !finished && stillAuthorized() && last === value && runCatching {
                    // One complete reread for Android 13's transient prefetch
                    // failure. Never retry a click or reuse a partial tree.
                    val after = try { tree() } catch (e: IllegalStateException) {
                        if (e.message != "UI_TREE_CHANGED" || !stillAuthorized() || last !== value) throw e
                        tree()
                    }
                    val check = AppleUiModel.parse(after.nodes, offlineContext, parsed)
                    val same = check.sameControls(parsed)
                    val stable = AppleCovers.plan(this, after.window, check, after.nodes, after.bounds) == plan
                    lastPreviews.put("stableLayout", stable).put("stableLabels", same)
                    after.window == read.window && same && stable && stillAuthorized()
                }.onFailure {
                    lastPreviews.put("treeFailure", when (it.message) {
                        "UI_TREE_CHANGED", "UI_UNEXPECTED_SCREEN", "UI_FOREGROUND_REQUIRED",
                        "UI_DOWNLOADED_CONTEXT_REQUIRED", "STALE_LIBRARY" -> it.message
                        else -> "other"
                    })
                }.getOrDefault(false)
            }) { result ->
                main.removeCallbacks(timeout)
                if (!finished) {
                    val items = payload.getJSONArray("items")
                    lastPreviews.put("status", result)
                        .put("header", payload.has("thumbKey"))
                        .put("headerBytes", payload.optString("thumb").length)
                        .put("thumbnails", (0 until items.length()).count { items.getJSONObject(it).has("thumb") })
                        .put("references", (0 until items.length()).count { items.getJSONObject(it).has("thumbKey") })
                    if (stillAuthorized() && last === value) finish(payload, null) else finish(null, "STALE_LIBRARY")
                }
            }
        }
        fun publish(end: Boolean = false, requireRoot: Boolean = false) { try {
            require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
            val read = tree()
            val value = frame(read, continued, started)
            require(!requireRoot || value.parsed.downloadedRoot) { "UI_UNEXPECTED_SCREEN" }
            if (end) require(continued?.parsed?.sameControls(value.parsed) == true) { "STALE_LIBRARY" }
            send(read, value, end)
        } catch (e: Exception) { finish(null, e.message ?: "UI_UNEXPECTED_SCREEN") } }
        var settlingFingerprint: String? = null
        var settlingSince = 0L
        fun waitChanged(before: String) {
            if (finished) return
            if (!stillAuthorized()) { finish(null, "AUTHORIZATION_DENIED"); return }
            try {
                val current = tree(); val parsed = AppleUiModel.parse(current.nodes, offlineContext, continued?.parsed)
                // Apple can publish the header several times while the first
                // real rows are still loading. It isn't a usable scroll page.
                if (parsed.fingerprint != before && (parsed.rows.isNotEmpty() || parsed.scroll == null && !parsed.playlist)) {
                    val now = android.os.SystemClock.elapsedRealtime()
                    if (settlingFingerprint != parsed.fingerprint) {
                        settlingFingerprint = parsed.fingerprint; settlingSince = now
                    } else if (now - settlingSince >= when {
                        parsed.visibleAlbumFingerprint != null && continued == null -> 1050L
                        parsed.playlist && !parsed.hiddenTitle -> 720L
                        else -> 450L
                    }) {
                        send(current, frame(current, continued, started)); return
                    }
                } else { settlingFingerprint = null }
                if (android.os.SystemClock.elapsedRealtime() >= deadline) { if (parent?.endsWith(":scroll") == true) publish(true) else finish(null, "UI_ACTION_TIMEOUT"); return }
                main.postDelayed({ waitChanged(before) }, 150)
            } catch (e: Exception) {
                // A transitioning window can be read again. Lost readiness is terminal and
                // must retain its actionable error rather than waiting out the UI deadline.
                val error = e.message ?: "UI_UNEXPECTED_SCREEN"
                if (error in setOf("UI_FOREGROUND_REQUIRED", "UI_UNEXPECTED_SCREEN", "UI_DOWNLOADED_CONTEXT_REQUIRED", "STALE_LIBRARY", "UI_TREE_CHANGED") && android.os.SystemClock.elapsedRealtime() < deadline) {
                    settlingFingerprint = null
                    main.postDelayed({ waitChanged(before) }, 150)
                } else finish(null, error)
            }
        }
        var rootSteps = 0
        val navigation = AppleRootNavigation()
        fun navigateRoot(current: Tree, path: String, kind: String, action: AppleRootNavigation.Action, parsed: ParsedAppleUi?) {
            navigation.started(action, parsed)
            try { perform(current, path, kind) } catch (e: Exception) {
                // Navigation can report false after its destination starts to
                // appear. Observe that destination, never click the action again.
                // This applies only to read-only root navigation, never playback.
                if (e.message != "UI_ACTION_FAILED") throw e
            }
        }
        fun root() {
            if (finished) return
            if (!stillAuthorized()) { finish(null, "AUTHORIZATION_DENIED"); return }
            if (android.os.SystemClock.elapsedRealtime() >= deadline || rootSteps++ > 20) { finish(null, if (lastActionFailure != null) "UI_ACTION_FAILED" else "UI_SETUP_REQUIRED"); return }
            try {
                val current = tree()
                AppleUiModel.postDispatchFailure(current.nodes)?.let { finish(null, it); return }
                val downloaded = AppleUiModel.downloaded(current.nodes)
                // A fresh root request can start several levels deep. These rows are used
                // only to tell when Back has settled. Publish still requires the real
                // Downloaded marker and re-parses before issuing any action IDs.
                val parsed = runCatching { AppleUiModel.parse(current.nodes, true) }.getOrNull()
                when (navigation.observe(parsed, downloaded != null, android.os.SystemClock.elapsedRealtime())) {
                    AppleRootNavigation.Decision.WAIT -> { rootNavigationWaits++; main.postDelayed({ root() }, 250); return }
                    AppleRootNavigation.Decision.PUBLISH -> {
                        if (section == null) { publish(requireRoot = true); return }
                        require(parsed?.downloadedRoot == true && stillAuthorized()) { "STALE_LIBRARY" }
                        val row = parsed.rows.singleOrNull { it.title == section && it.browsable && !it.playable }
                            ?: error("UNSUPPORTED_CAPABILITY")
                        val control = current.nodes.single { it.path == row.path }
                        offlineContext = true
                        started = SystemClock.uptimeMillis()
                        perform(current, row.path, "browse", signature(control))
                        main.postDelayed({ waitChanged(parsed.fingerprint) }, 200)
                        return
                    }
                    AppleRootNavigation.Decision.NAVIGATE -> Unit
                }
                if (downloaded != null && AppleUiModel.libraryTab(current.nodes)?.selected == true) { val action = AppleUiModel.clickable(current.nodes, downloaded) ?: error("UI_ACTION_FAILED"); navigateRoot(current, action.path, "browse", AppleRootNavigation.Action.DOWNLOADS, parsed); offlineContext = true; main.postDelayed({ root() }, 250); return }
                val back = AppleUiModel.back(current.nodes)
                if (back != null && AppleUiModel.libraryTab(current.nodes)?.selected == true) { navigateRoot(current, back.path, "back", AppleRootNavigation.Action.BACK, parsed); main.postDelayed({ root() }, 250); return }
                val tab = AppleUiModel.libraryTab(current.nodes)
                if (tab == null) { main.postDelayed({ root() }, 250); return }
                if (AppleUiModel.libraryTabNeedsSettling(current.nodes)) {
                    rootSettlingWaits++
                    main.postDelayed({ root() }, 250); return
                }
                val action = AppleUiModel.clickable(current.nodes, tab) ?: error("UI_ACTION_FAILED")
                navigateRoot(current, action.path, "browse", AppleRootNavigation.Action.LIBRARY, parsed); main.postDelayed({ root() }, 250)
            } catch (e: Exception) {
                if (e.message in setOf("UI_FOREGROUND_REQUIRED", "STALE_LIBRARY", "UI_TREE_CHANGED")) {
                    if (e.message == "UI_FOREGROUND_REQUIRED" && rootSteps == 1) {
                        val intent = packageManager.getLaunchIntentForPackage(PACKAGE) ?: return finish(null, "MISSING_SOURCE")
                        startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
                    }
                    main.postDelayed({ root() }, 250)
                } else finish(null, e.message ?: "UI_UNEXPECTED_SCREEN")
            }
        }
        try {
            readiness()?.let { error(it) }
            if (parent == null || section != null) {
                require(section == null || (section in setOf("Playlists", "Albums", "Artists", "Songs") &&
                    page == 0 && AppleCovers.supported(this))) { "INVALID_ARGUMENT" }
                offlineContext = false; last = null; lastActionFailure = null; rootSettlingWaits = 0; rootNavigationWaits = 0; root() }
            else {
                val (current, action) = validate(parent, revision ?: "")
                require(action.kind in setOf("browse", "back", "scroll", "previous")) { "UNSUPPORTED_CAPABILITY" }
                if (action.kind == "scroll" || action.kind == "previous") continued = last
                started = SystemClock.uptimeMillis()
                val before = last!!.parsed.fingerprint
                require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
                perform(current, action.path, action.kind, action.signature)
                main.postDelayed({ waitChanged(before) }, 200)
            }
        } catch (e: Exception) { finish(null, e.message ?: "UI_UNEXPECTED_SCREEN") }
    }
}
