package org.dx340.remote.host

import android.accessibilityservice.AccessibilityService
import androidx.core.view.accessibility.AccessibilityNodeInfoCompat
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
import org.dx340.remote.sources.ApplePlayerPanel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** Opt-in Apple Music UI actions. No coordinate input, account screens or private files.
 * System Back is confined to verified player panels during library or lyrics requests. */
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
    private var checkingPage = false
    private var coveredPage: Pair<String, ApplePageVisibility.Surface>? = null
    val coveredRevision get() = coveredPage?.first
    private var lastReadiness = "not-bound"
    private var lastValidation: JSONObject? = null
    private var lastActionFailure: JSONObject? = null
    private var renewalState = "idle"
    private var interruptedSelections = 0
    private var recoveredSelections = 0
    private var discardedRedraws = 0
    private var renewalRedraws = 0
    private var renewalLayout = "none"
    private var lastPreviews = JSONObject()
    private var lastReadMs = 0L
    private var pageReadRetries = 0
    private var lastPartialRead = "none"
    private var sectionReturns = 0
    private var songWalks = 0
    private var songScreens = 0
    private var songReadCount = 0
    private var songReadMs = 0L
    private var songScrollReuses = 0
    private var songSearchStage = "idle"
    private var songSearchReads = 0
    private var songSearchReturns = 0
    private var songSearchEdits = 0
    private var songWakeReads = 0
    private var collectionReturns = 0
    private var playlistChecks = 0
    private var emptyPlaylists = 0
    private var postPlayChecks = 0
    private var playlistTopReturns = 0
    private var playlistScrolls = 0
    private var lastPlaylistView = "none"
    private var lastPlaylistRead = "none"
    private var playlistWakeWaits = 0
    private var playlistRedraws = 0
    private var settledPlaylistReads = 0
    private var discScrolls = 0
    private var discJoins = 0
    private var previousChecks = 0
    private var previousReturns = 0
    private var rootSettlingWaits = 0
    private var rootNavigationWaits = 0
    private var panelSteps = 0
    private var lastNavigation = JSONObject()
    private data class Tree(val window: Int, val nodes: List<UiNode>, val bounds: Map<String, Rect>,
                            val trackText: Map<String, String>)
    private data class Action(val path: String, val kind: String, val signature: String,
                              val button: ApplePlaylistControls.Button? = null)
    private data class Frame(val revision: String, val window: Int, val parsed: ParsedAppleUi, val actions: Map<String, Action>,
                             val collection: String, val positions: Map<String, Int>,
                             val page: Int, val first: AppleSectionReturn?,
                             val surface: ApplePageVisibility.Surface?, val renewed: Boolean = false,
                             val firstPlaylistRead: Boolean = false, val walkBefore: Int? = null,
                             val searchable: Boolean = false, val songQuery: String? = null,
                             val opening: ApplePlaylistControls? = null, val controls: ApplePlaylistControls? = null,
                             val checkOnly: Boolean = false) {
        fun songRows() = if (surface == ApplePageVisibility.Surface.SECTION &&
            first?.section == "Songs" && first.child == null)
            AppleSongWalk.rows(parsed, positions, page) else null
        fun acceptsWalk(target: Int, requestedPage: Int?) = walkBefore != null && target < walkBefore &&
            page < 10000 && (requestedPage == null || requestedPage == page + 1) &&
            songRows()?.last()?.position?.let { it < target } == true
        fun mayReturnToSongs() = surface == ApplePageVisibility.Surface.SECTION &&
            first?.canReturnToSongs(page, parsed, parsed) == true
        fun mayReturnToPlaylist() = surface == ApplePageVisibility.Surface.PLAYLIST &&
            opening != null && controls == null && first?.canReturnToPlaylist(page, parsed, parsed) == true
        fun mayCheckPlaylist() = (checkOnly || renewed || firstPlaylistRead && page == 1) && checkable()
        fun checkable() = surface == ApplePageVisibility.Surface.PLAYLIST && when (page) {
            0 -> first?.child?.canCheck(parsed) == true
            1 -> first?.child?.complete(parsed, positions) == true
            else -> false
        }
    }
    override fun onServiceConnected() { instance = this; notifyHost(true) }
    override fun onUnbind(intent: android.content.Intent?): Boolean { instance = null; cancelOperation?.invoke("UI_PERMISSION_REQUIRED"); main.removeCallbacksAndMessages(null); last = null; notifyHost(true); return super.onUnbind(intent) }
    override fun onInterrupt() { last = null; offlineContext = false; cancelOperation?.invoke("UI_ACTION_INTERRUPTED"); notifyHost(true) }
    fun invalidateLibrary() { last = null; coveredPage = null; offlineContext = false; cancelOperation?.invoke("STALE_LIBRARY") }
    fun libraryDiagnostic() = JSONObject().put("hasFrame", last != null).put("busy", busy)
        .put("playlistPage", last?.takeIf { it.checkable() }?.page ?: -1)
        .put("playlistControls", last?.controls != null)
        .put("offlineContext", offlineContext).put("renewal", renewalState).put("lastReadMs", lastReadMs)
        .put("lastNavigation", lastNavigation).put("pageReadRetries", pageReadRetries)
        .put("lastPartialRead", lastPartialRead)
        .put("discardedRedraws", discardedRedraws)
        .put("interruptedSelections", interruptedSelections).put("recoveredSelections", recoveredSelections)
        .put("discScrolls", discScrolls).put("discJoins", discJoins)
        .put("sectionReturns", sectionReturns).put("collectionReturns", collectionReturns)
        .put("songWalks", songWalks).put("songScreens", songScreens)
        .put("songReadCount", songReadCount).put("songReadMs", songReadMs).put("songScrollReuses", songScrollReuses)
        .put("songSearchStage", songSearchStage).put("songSearchReads", songSearchReads)
        .put("songSearchReturns", songSearchReturns).put("songSearchEdits", songSearchEdits)
        .put("songWakeReads", songWakeReads)
        .put("playlistChecks", playlistChecks).put("emptyPlaylists", emptyPlaylists)
        .put("postPlayChecks", postPlayChecks)
        .put("playlistTopReturns", playlistTopReturns)
        .put("playlistScrolls", playlistScrolls).put("lastPlaylistView", lastPlaylistView)
        .put("lastPlaylistRead", lastPlaylistRead)
        .put("playlistWakeWaits", playlistWakeWaits).put("settledPlaylistReads", settledPlaylistReads)
        .put("playlistRedraws", playlistRedraws)
        .put("previousChecks", previousChecks).put("previousReturns", previousReturns)
        .put("renewalRedraws", renewalRedraws).put("renewalLayout", renewalLayout).put("previews", lastPreviews)
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.packageName?.toString() != PACKAGE) return
        if (event.eventType == AccessibilityEvent.TYPE_VIEW_SCROLLED) {
            scrollReport = LibraryViewport.Range(event.windowId, event.source?.viewIdResourceName.orEmpty(),
                event.fromIndex, event.toIndex, event.itemCount, event.eventTime)
        }
        schedulePageCheck()
    }

    private fun schedulePageCheck() {
        if (eventPending) return
        eventPending = true
        main.postDelayed({
            eventPending = false
            notifyHost()
            checkPage()
        }, 500)
    }

    // Only IDs, classes and tab state for these controls. No labels, pixels,
    // scrolling, wake, lyrics or Back action in this event handler.
    private fun visibleSurface(root: AccessibilityNodeInfo): ApplePageVisibility.Surface? {
        if (root.className != "android.widget.FrameLayout" || root.childCount !in 2..12) return null
        fun visible(parent: AccessibilityNodeInfo) = (0 until parent.childCount).mapNotNull { i ->
            val node = if (Build.VERSION.SDK_INT >= 33) parent.getChild(i, 0) else parent.getChild(i)
            node?.takeIf { it.isVisibleToUser && it.windowId == root.windowId &&
                it.packageName?.toString() == PACKAGE && !it.isPassword && !it.isEditable }
        }
        fun kind(node: AccessibilityNodeInfo) = node.viewIdResourceName.orEmpty() to node.className.toString()
        val roots = visible(root)
        val player = roots.singleOrNull { it.viewIdResourceName == ApplePageVisibility.PLAYER } ?: return null
        if (player.className != "android.view.ViewGroup" || player.childCount !in 1..24) return null
        if (ApplePageVisibility.covered(visible(player).map(::kind))) return ApplePageVisibility.Surface.PLAYER
        val bar = roots.singleOrNull {
            it.className == "android.view.ViewGroup" && it.viewIdResourceName.isNullOrEmpty() && it.childCount == 5
        }
        if (bar != null && ApplePageVisibility.outsideLibrary(visible(bar).map {
                ApplePageVisibility.Tab(it.viewIdResourceName.orEmpty(), it.className.toString(), it.isSelected, it.isClickable)
            })) return ApplePageVisibility.Surface.OTHER_TAB
        return ApplePageVisibility.surface(roots.map(::kind))
    }

    private fun checkPage() {
        val page = last ?: return
        if (busy || checkingPage || page.parsed.downloadedRoot) return
        val host = HostService.instance ?: return
        val controllers = host.activeControllers.takeIf { it.isNotEmpty() } ?: return
        fun current() = runCatching {
            if (busy || last !== page || !offlineContext || HostService.instance !== host ||
                host.activeControllers.none { it in controllers } || host.sources.selected != PACKAGE ||
                readiness() != null || !LibraryWake.permitted(this) || !AppleCovers.supported(this))
                return@runCatching null
            val root = if (Build.VERSION.SDK_INT >= 33) getRootInActiveWindow(0) else rootInActiveWindow
            if (root?.windowId != page.window || root.packageName?.toString() != PACKAGE ||
                !root.isVisibleToUser || root.isPassword || root.isEditable || !focused(page.window))
                return@runCatching null
            visibleSurface(root)
        }.getOrNull()
        val changed = current() ?: return
        if (!ApplePageVisibility.changed(page.surface, changed)) return
        checkingPage = true
        main.postDelayed({
            checkingPage = false
            if (current() == changed) {
                coveredPage = page.revision to changed
                last = null
                offlineContext = false
                notifyHost(true)
            }
        }, 200)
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
        val capture = AppleLyrics.TextCapture(readLyrics)
        val pending = ArrayDeque<Pair<AccessibilityNodeInfo, String>>(); pending.add(root to "0")
        while (pending.isNotEmpty()) {
            check(nodes.size < 400) { "UI_TREE_LIMIT" }
            val (node, path) = pending.removeFirst()
            if (node.packageName?.toString() != PACKAGE || node.isPassword || node.isEditable || !node.isVisibleToUser) continue
            val actions = node.actionList.map { it.id }
            bounds[path] = Rect().also(node::getBoundsInScreen)
            val parent = path.substringBeforeLast('.', "").takeIf { it.isNotEmpty() }
            val id = node.viewIdResourceName.orEmpty()
            val lyric = capture.visit(path, parent, id) { node.text }
            nodes.add(UiNode(path, parent, id,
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
        return Tree(root.windowId, nodes, bounds, capture.text)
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
            .put("rootNavigationWaits", rootNavigationWaits).put("lastNavigation", lastNavigation).put("nodes", JSONArray().apply { current.nodes.forEach { n ->
            put(JSONObject().put("path", n.path).put("bounds", current.bounds[n.path]?.flattenToString())
                .put("id", n.id).put("text", n.text).put("description", n.description)
                .put("class", n.className).put("enabled", n.enabled).put("clickable", n.clickable).put("selected", n.selected).put("forward", n.forward)
                .put("backward", n.backward).put("row", n.row).put("column", n.column)
                .put("count", n.count).apply {
                    if (n.id == "$PACKAGE:id/library_details_list" && (n.forward || n.backward)) {
                        val actions = runCatching { liveControl(current, n.path).actionList.map { it.id } }.getOrNull()
                        if (actions != null) put("scrollToPosition",
                            AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_TO_POSITION.id in actions)
                    }
                })
        } })
    }
    private fun liveControl(tree: Tree, path: String, expectedSignature: String? = null): AccessibilityNodeInfo {
        val node = tree.nodes.firstOrNull { it.path == path } ?: error("STALE_LIBRARY")
        require(expectedSignature == null || expectedSignature == signature(node)) { "STALE_LIBRARY" }
        readiness()?.let { error(it) }
        var live = rootInActiveWindow ?: error("UI_FOREGROUND_REQUIRED")
        require(live.packageName?.toString() == PACKAGE && live.windowId == tree.window) { "STALE_LIBRARY" }
        for (index in path.split('.').drop(1)) live = live.getChild(index.toInt()) ?: error("STALE_LIBRARY")
        require(live.refresh() && live.isVisibleToUser && live.isEnabled && live.className?.toString() == node.className &&
            live.viewIdResourceName.orEmpty() == node.id && live.text?.toString().orEmpty().take(512) == node.text && live.contentDescription?.toString().orEmpty().take(256) == node.description) { "STALE_LIBRARY" }
        return live
    }
    private fun perform(tree: Tree, path: String, kind: String, expectedSignature: String? = null,
                        previewScroll: Boolean = false,
                        beforeClick: ((AccessibilityNodeInfo) -> Unit)? = null) {
        val live = liveControl(tree, path, expectedSignature)
        val action = when (kind) {
            "scroll" -> AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
            "previous" -> AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
            else -> AccessibilityNodeInfo.ACTION_CLICK
        }
        beforeClick?.invoke(live)
        // A full-page advance can skip the images behind the title bar and
        // mini player. Ask the same live list for overlapping viewports where
        // it explicitly implements fractional scrolling. No gestures or retry.
        val granular = previewScroll && (kind == "scroll" || kind == "previous") &&
            live.className?.toString() == "androidx.recyclerview.widget.RecyclerView" &&
            live.viewIdResourceName in setOf("$PACKAGE:id/library_details_list", "$PACKAGE:id/recycler_view") &&
            live.isScrollable && !live.isEditable && !live.isPassword &&
            AccessibilityNodeInfoCompat.wrap(live).isGranularScrollingSupported
        val accepted = if (granular) live.performAction(action, android.os.Bundle().apply {
            putFloat(AccessibilityNodeInfoCompat.ACTION_ARGUMENT_SCROLL_AMOUNT_FLOAT, .58f)
        }) else live.performAction(action)
        if (!accepted) {
            // Bounded public-UI evidence for the debug receiver; never relax/replay an action.
            val node = tree.nodes.single { it.path == path }
            lastActionFailure = JSONObject().put("kind", kind).put("window", tree.window).put("path", path)
                .put("id", node.id).put("text", node.text).put("description", node.description)
                .put("selected", node.selected).put("clickable", node.clickable)
            error("UI_ACTION_FAILED")
        }
    }
    // Ordinary trees ignore editable fields. Only an explicitly requested
    // Songs search may inspect the one pinned field. Never copy its contents
    // into the tree, logs, control IDs or the response.
    private fun songField(read: Tree, parsed: ParsedAppleUi, expected: String?): AccessibilityNodeInfo {
        songSearchStage = "check-screen"
        val view = AppleSongSearch.view(read.nodes, parsed, expected != null) ?: error("STALE_LIBRARY")
        songSearchStage = "check-search-view"
        val search = liveControl(read, view.path)
        songSearchStage = "find-field"
        val field = search.findAccessibilityNodeInfosByViewId(AppleSongSearch.FIELD).singleOrNull()
            ?: error("UI_UNEXPECTED_SCREEN")
        songSearchStage = "check-field"
        require(field.refresh() && field.windowId == read.window && field.packageName?.toString() == PACKAGE &&
            field.viewIdResourceName == AppleSongSearch.FIELD && field.className?.toString() == AppleSongSearch.FIELD_CLASS &&
            field.isEnabled && field.isVisibleToUser && field.isEditable && !field.isPassword && !field.isFocused &&
            (field.hintText?.toString() == AppleSongSearch.HINT || field.contentDescription?.toString() == AppleSongSearch.HINT) &&
            field.actionList.any { it.id == AccessibilityNodeInfo.ACTION_SET_TEXT }) { "STALE_LIBRARY" }
        songSearchStage = "check-value"
        require(AppleSongSearch.matches(expected, field.text, field.isShowingHintText)) { "STALE_LIBRARY" }
        songSearchStage = "field-ready"
        return field
    }

    private fun filterSongs(revision: String, query: String, allowed: () -> Boolean,
                            publish: (Tree, Frame) -> Unit, fail: (String) -> Unit) {
        songSearchStage = "check-revision"
        val issued = last ?: error("STALE_LIBRARY")
        require(issued.searchable && issued.revision == revision && query != issued.songQuery.orEmpty() &&
            offlineContext && allowed()) { "STALE_LIBRARY" }
        val deadline = SystemClock.elapsedRealtime() + 7850L
        val route = AppleSongSearch.Route(clear = query.isEmpty())
        val settle = AppleSongSearch.Settle()
        val expected = query.takeIf { it.isNotEmpty() }
        var since = SystemClock.uptimeMillis()
        fun live() = last === issued && offlineContext && allowed() && readiness() == null &&
            focused(issued.window) && SystemClock.elapsedRealtime() < deadline
        fun navigate(read: Tree, page: ParsedAppleUi, up: Boolean) {
            val label = AppleSongSearch.navigationLabel(read.nodes, page, up) ?: error("STALE_LIBRARY")
            val control = read.nodes.single { it.path == label.parent }
            perform(read, control.path, if (up) "back" else "browse", signature(control)) { node ->
                val child = node.getChild(label.path.substringAfterLast('.').toInt())
                require(node.windowId == issued.window && node.packageName?.toString() == PACKAGE &&
                    node.isClickable && !node.isEditable && !node.isPassword &&
                    child != null && child.windowId == issued.window && child.packageName?.toString() == PACKAGE &&
                    child.isVisibleToUser && child.isEnabled && !child.isClickable && !child.isPassword && !child.isEditable &&
                    child.className?.toString() == label.className && child.viewIdResourceName.orEmpty() == label.id &&
                    child.text?.toString().orEmpty() == label.text &&
                    child.contentDescription?.toString().orEmpty() == label.description && live()) { "STALE_LIBRARY" }
                since = SystemClock.uptimeMillis()
            }
            if (up) songSearchReturns++
        }
        fun act(read: Tree, page: ParsedAppleUi, field: AccessibilityNodeInfo?) {
            require(live() && read.window == issued.window) { "STALE_LIBRARY" }
            settle.reset()
            when (route.advance(page.previous != null)) {
                AppleSongSearch.Action.UP -> navigate(read, page, true)
                AppleSongSearch.Action.SONGS -> navigate(read, page, false)
                AppleSongSearch.Action.EDIT -> {
                    val args = android.os.Bundle().apply {
                        putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, query)
                    }
                    require(field != null && live()) { "STALE_LIBRARY" }
                    since = SystemClock.uptimeMillis()
                    require(field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) { "UI_ACTION_FAILED" }
                    songSearchEdits++
                }
                AppleSongSearch.Action.PUBLISH -> {
                    val result = frame(read, since = since, section = "Songs", parsed = page, songQuery = expected)
                    require(result.searchable) { "STALE_LIBRARY" }
                    songSearchStage = "published"
                    publish(read, result)
                    return
                }
            }
            songSearchStage = route.stage.name
        }

        // Do not leave an edited page. Require the current revision, the
        // complete issued rows and our own exact text (or an empty field).
        val (read, page) = readIssued(issued, null)
        require(live()) { "STALE_LIBRARY" }
        songSearchStage = "check-page"
        if (!issued.parsed.sameControls(page)) changed("search", "", issued, read, page)
        require(page.previous != null || AppleSongSearch.atStart(read.nodes, page, issued.songQuery != null)) {
            "STALE_LIBRARY"
        }
        scrollReport = null
        act(read, page, songField(read, page, issued.songQuery))

        fun sample() {
            if (!live()) return fail("STALE_LIBRARY")
            val stage = route.stage
            val downloads = stage == AppleSongSearch.Stage.DOWNLOADS
            val results = stage == AppleSongSearch.Stage.RESULTS
            val term = if (results) expected else null
            try {
                songSearchReads++
                val current = tree()
                if (current.window != issued.window || !live()) return fail("STALE_LIBRARY")
                val nodes = current.nodes
                val parsed = AppleUiModel.parse(nodes, !downloads)
                val destination = if (downloads) {
                    AppleSongSearch.navigationLabel(nodes, parsed, false) != null
                } else AppleSongSearch.atStart(nodes, parsed, term != null)
                if (!destination) settle.reset()
                else if (settle.ready(parsed, SystemClock.elapsedRealtime(), results)) {
                    // Resolve the field on the new page, never reuse a handle
                    // from before navigation. Clearing via re-entry needs no edit.
                    val field = if (downloads) null else songField(current, parsed, term)
                    act(current, parsed, field)
                    if (route.stage == AppleSongSearch.Stage.FINISHED) return
                }
            } catch (e: Exception) {
                // Only a read between actions may be resampled. A click or
                // text dispatch (including a false return) is always terminal.
                if (stage != route.stage || e.message !in setOf("UI_TREE_CHANGED", "UI_UNEXPECTED_SCREEN",
                        "UI_DOWNLOADED_CONTEXT_REQUIRED") || last !== issued)
                    return fail(e.message ?: "UI_UNEXPECTED_SCREEN")
                settle.reset()
            }
            main.postDelayed({ sample() }, if (route.stage == AppleSongSearch.Stage.RESULTS && !results) 550 else 225)
        }
        main.postDelayed({ sample() }, if (route.stage == AppleSongSearch.Stage.RESULTS) 550 else 225)
    }

    private fun frame(tree: Tree, continued: Frame? = null, since: Long = Long.MAX_VALUE,
                      page: Int = continued?.page ?: 0, section: String? = null, parent: String? = null,
                      renewed: Boolean = false, initialScroll: Boolean = false,
                      parsed: ParsedAppleUi = AppleUiModel.parse(tree.nodes, offlineContext, continued?.parsed),
                      songQuery: String? = continued?.songQuery): Frame {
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
        val origin = last
        val folder = origin?.actions?.get(parent)?.takeIf { it.kind == "browse" }
        val first = when {
            songQuery != null -> null
            continued != null -> continued.first
            page != 0 -> null
            section != null -> AppleSectionReturn.capture(section, parsed, positions)
            origin != null && folder != null && origin.page == 0 && origin.window == tree.window &&
                origin.first?.matches(origin.parsed, origin.positions) == true -> {
                val index = origin.parsed.rows.indexOfFirst { it.path == folder.path }
                origin.first.openChild(index, parsed, positions, tree.nodes)
            }
            else -> null
        }
        val surface = ApplePageVisibility.surface(tree.nodes.filter { it.parent == "0" }.map { it.id to it.className })
        val searchable = offlineContext && (section == "Songs" || continued?.searchable == true ||
            origin?.parsed?.downloadedRoot == true && folder != null && origin.window == tree.window &&
                origin.parsed.rows.any { it.path == folder.path && it.title == "Songs" }) &&
            AppleSongSearch.view(tree.nodes, parsed, songQuery != null) != null
        if (songQuery != null) {
            require(searchable) { "STALE_LIBRARY" }
            songField(tree, parsed, songQuery)
        }
        // Bind the pair only when a user actually opened a Downloaded
        // playlist. A scrolled view or a similar title cannot grant it.
        val candidate = if (offlineContext && parsed.playlist && songQuery == null &&
            surface == ApplePageVisibility.Surface.PLAYLIST && AppleCovers.supported(this) &&
            (page == 0 && parsed.previous == null ||
                page == 1 && first?.child?.complete(parsed, positions) == true))
            ApplePlaylistControls.capture(parsed, tree.nodes) else null
        val opening = if (continued != null) continued.opening else candidate?.takeIf {
            val source = origin?.parsed
            source?.title == "Playlists" && !source.playlist && !source.downloadedRoot &&
                folder != null && origin.window == tree.window && source.rows.any { row ->
                    row.path == folder.path && row.browsable && !row.playable &&
                        (row.title == parsed.title || row.title == "Favourite Songs" &&
                            parsed.title == "Favourite Songs\u00a0\u00a0")
                }
        }
        val controls = candidate?.takeIf { opening != null && it.covers(opening) }
        if (controls != null) for (button in ApplePlaylistControls.Button.entries) {
            val node = controls[button]
            actions["ui:$session:playlist-${button.name.lowercase()}"] =
                Action(node.path, "play", signature(node), button)
        }
        return Frame(revision, tree.window, parsed, actions, continued?.collection ?: session, positions,
            page, first, surface, renewed, firstPlaylistRead = initialScroll && page == 1 &&
                continued?.page == 0 && continued.actions[parent]?.kind == "scroll",
            searchable = searchable, songQuery = songQuery, opening = opening, controls = controls)
            .also { last = it; coveredPage = null }
    }
    private fun result(frame: Frame, page: Int, end: Boolean = false): JSONObject {
        val entries = frame.actions.entries.filter { it.value.button == null && it.value.kind in setOf("play", "browse", "disabled") }
        val scroll = frame.actions.entries.firstOrNull { it.value.kind == "scroll" }?.key
        val previous = frame.actions.entries.firstOrNull { it.value.kind == "previous" }?.key
        val back = frame.actions.entries.firstOrNull { it.value.kind == "back" }?.key
        return JSONObject().put("uiAssisted", true).put("title", frame.parsed.title).put("revision", frame.revision).put("page", page)
            .put("continuous", !frame.parsed.downloadedRoot).put("collectionId", frame.collection)
            .put("previousId", previous ?: JSONObject.NULL)
            .put("parent", scroll ?: "ui:current").put("backId", back ?: JSONObject.NULL).put("nextPage", if (!end && scroll != null) page + 1 else JSONObject.NULL)
            .put("atEnd", end)
            .apply {
                if (!end && frame.controls != null) frame.actions.forEach { (id, action) ->
                    action.button?.let { put(it.key, id) }
                }
                if (frame.searchable && LibraryWake.permitted(this@AppleMusicAccessibilityService) &&
                    AppleCovers.supported(this@AppleMusicAccessibilityService)) {
                    put("appleSongSearch", true)
                    // Echo only the request we issued, never editable screen text.
                    if (frame.songQuery != null) put("appleSongQuery", frame.songQuery)
                }
                if (!end && frame.checkable() && LibraryWake.permitted(this@AppleMusicAccessibilityService) &&
                    AppleCovers.supported(this@AppleMusicAccessibilityService)) {
                    put("applePlaylistReturn", true)
                    if (frame.firstPlaylistRead && page == 1) put("applePlaylistFirstRead", true)
                }
            }
            .put("items", JSONArray().apply { entries.forEachIndexed { i, entry ->
                val row = frame.parsed.rows[i]
                put(JSONObject().put("id", entry.key).put("rowKey", LibraryViewport.key(row, frame.parsed.identities.getOrNull(i)))
                    .put("position", row.index ?: frame.positions[row.path] ?: JSONObject.NULL)
                    .put("title", row.title).put("subtitle", row.subtitle).put("playable", row.playable).put("browsable", row.browsable))
            } })
    }
    fun pageIssue(item: String, revision: String, play: Boolean, requestedPage: Int? = null): String? {
        if (busy) return "UI_BUSY"
        coveredPage?.takeIf { revision == it.first }?.let {
            return if (it.second == ApplePageVisibility.Surface.PLAYER) "UI_PLAYER_COVERED" else "STALE_LIBRARY"
        }
        val page = last?.takeIf { it.revision == revision } ?: return "STALE_LIBRARY"
        if (page.checkOnly && (play || item != ApplePlaylistCheck.PARENT)) return "STALE_LIBRARY"
        if (item == AppleSongSearch.PARENT) songSearchStage = "preflight"
        if (item == AppleSongSearch.PARENT)
            return if (!play && (requestedPage == null || requestedPage == 0) && offlineContext &&
                page.searchable && LibraryWake.permitted(this) && AppleCovers.supported(this)) null else "STALE_LIBRARY"
        if (item.startsWith(AppleSongWalk.PREFIX)) {
            val target = AppleSongWalk.target(item) ?: return "STALE_LIBRARY"
            return if (!play && offlineContext && page.acceptsWalk(target, requestedPage) &&
                LibraryWake.permitted(this) && AppleCovers.supported(this)) null else "STALE_LIBRARY"
        }
        if (item == AppleSectionReturn.FIRST_SONGS)
            return if (!play && (requestedPage == null || requestedPage == 0) &&
                page.mayReturnToSongs() && offlineContext &&
                LibraryWake.permitted(this) && AppleCovers.supported(this)) null else "STALE_LIBRARY"
        if (item == AppleSectionReturn.FIRST_PLAYLIST)
            return if (!play && (requestedPage == null || requestedPage == 0) &&
                page.mayReturnToPlaylist() && offlineContext &&
                LibraryWake.permitted(this) && AppleCovers.supported(this)) null else "STALE_LIBRARY"
        if (item == ApplePlaylistCheck.PARENT)
            return if (!play && (requestedPage == null || requestedPage == page.page) &&
                page.mayCheckPlaylist() && offlineContext &&
                LibraryWake.permitted(this) && AppleCovers.supported(this)) null else "STALE_LIBRARY"
        val action = page.actions[item] ?: return "EXPIRED_ITEM"
        val valid = if (play) action.kind == "play" else action.kind in setOf("browse", "back", "scroll", "previous")
        return if (valid) null else "UNSUPPORTED_CAPABILITY"
    }

    fun preparePage(item: String, revision: String, play: Boolean, authorized: () -> Boolean,
                    done: (String?) -> Unit, waking: Boolean) {
        pageIssue(item, revision, play)?.let { return done(it) }
        val page = last ?: return done("STALE_LIBRARY")
        val settleSearch = waking && (item == AppleSongSearch.PARENT || page.songQuery != null)
        val settlePlaylist = waking && (play || item == ApplePlaylistCheck.PARENT) &&
            page.checkable() && LibraryWake.permitted(this) && AppleCovers.supported(this)
        if (settlePlaylist) playlistWakeWaits++
        busy = true
        val operation = ApplePageReturn(SystemClock::elapsedRealtime, { delay, task -> main.postDelayed(task, delay) },
            issue = {
                when {
                    last !== page -> "STALE_LIBRARY"
                    !authorized() -> "AUTHORIZATION_DENIED"
                    else -> readiness()
                }
            },
            window = {
                // A default descendant prefetch here races the full read immediately
                // afterwards on Android 13. Only the window identity is needed.
                val root = if (Build.VERSION.SDK_INT >= 33) getRootInActiveWindow(0) else rootInActiveWindow
                when {
                    root?.packageName == null -> ApplePageReturn.Window.TRANSITION
                    root.packageName.toString() != PACKAGE ->
                        if (root.packageName.toString() != packageName && focused(root.windowId))
                            ApplePageReturn.Window.MISSING else ApplePageReturn.Window.TRANSITION
                    root.windowId != page.window -> ApplePageReturn.Window.CHANGED
                    !root.isVisibleToUser || root.isEditable || root.isPassword || !focused(page.window) ->
                        ApplePageReturn.Window.OBSCURED
                    else -> ApplePageReturn.Window.READY
                }
            },
            mayLaunch = { LibraryWake.permitted(this) && AppleCovers.supported(this) },
            launch = {
                val intent = packageManager.getLaunchIntentForPackage(PACKAGE) ?: error("MISSING_SOURCE")
                startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
            },
            done = { error ->
                busy = false
                cancelOperation = null
                // A SearchView and its list can be cached across sleep. Drop
                // those nodes before comparing the new snapshot with the
                // issued one. Never retry a page change or an action.
                val issue = if (error == null && settleSearch && Build.VERSION.SDK_INT >= 33) {
                    runCatching {
                        require(last === page && authorized() && focused(page.window)) { "STALE_LIBRARY" }
                        clearPageCache(page.window)
                        songWakeReads++
                    }.exceptionOrNull()?.let { "STALE_LIBRARY" }
                } else error
                done(issue)
            }, settlePlaylist = settlePlaylist || settleSearch)
        cancelOperation = operation::cancel
        operation.start()
    }

    private data class Validated(val tree: Tree, val action: Action, val page: ParsedAppleUi)
    private fun clearPageCache(window: Int) {
        if (Build.VERSION.SDK_INT < 33) return
        val root = getRootInActiveWindow(0)
        require(root?.windowId == window && root.packageName?.toString() == PACKAGE) { "STALE_LIBRARY" }
        clearCachedSubtree(root)
    }
    private fun discardInterruptedRead(window: Int) {
        if (Build.VERSION.SDK_INT >= 33) clearPageCache(window)
        pageReadRetries++
    }

    private fun changed(kind: String, path: String, previous: Frame, current: Tree, parsed: ParsedAppleUi): Nothing {
        fun details(window: Int, value: ParsedAppleUi) = JSONObject().put("window", window).put("title", value.title)
            .put("fingerprint", value.fingerprint).put("back", value.back).put("scroll", value.scroll)
            .put("previous", value.previous).put("elements", value.collectionSize)
            .put("rows", JSONArray().apply { value.rows.forEach { row -> put(JSONObject().put("path", row.path)
                .put("title", row.title).put("subtitle", row.subtitle).put("playable", row.playable).put("browsable", row.browsable)) } })
        // Bounded public-UI metadata for the debug receiver; never used to relax validation.
        lastValidation = JSONObject().put("kind", kind).put("actionPath", path)
            .put("previous", details(previous.window, previous.parsed)).put("current", details(current.window, parsed))
        error("STALE_LIBRARY")
    }

    private fun validate(item: String, revision: String, kind: String? = null,
                         observe: ((Tree?) -> Unit)? = null): Validated {
        val previous = last ?: error("STALE_LIBRARY")
        require(revision == previous.revision) { "STALE_LIBRARY" }
        val action = previous.actions[item] ?: error("EXPIRED_ITEM")
        require(kind == null || action.kind == kind) { "UNSUPPORTED_CAPABILITY" }
        val (current, parsed) = readIssued(previous, observe)
        return validateIssued(kind, action, previous, current, parsed)
    }

    // Wake can leave a partially populated Android cache even after
    // focus returns to the right activity. Discard the whole snapshot.
    private fun readIssued(previous: Frame, observe: ((Tree?) -> Unit)?): Pair<Tree, ParsedAppleUi> {
        var sample: List<UiNode> = emptyList()
        var partial: String? = null
        return ApplePageRead.onceMore(ifCurrent = { issue ->
            val reason = partial ?: if (issue == "UI_TREE_CHANGED") "tree"
                else ApplePageRead.incomplete(previous.parsed, sample)
            lastPartialRead = reason ?: "unrecognized"
            if (reason == null || last !== previous || !offlineContext || !focused(previous.window)) false
            else {
                discardInterruptedRead(previous.window)
                true
            }
        }) {
            observe?.invoke(null)
            val read = tree()
            require(last === previous && read.window == previous.window && focused(read.window)) { "STALE_LIBRARY" }
            if (AppleUiModel.libraryTab(read.nodes) == null && AppleCovers.supported(this) && panel(read) != null)
                error("UI_PLAYER_COVERED")
            sample = read.nodes
            if (previous.searchable) {
                partial = ApplePageRead.incompleteSongs(previous.parsed, sample)
                check(partial == null) { "UI_TREE_CHANGED" }
            }
            observe?.invoke(read)
            read to AppleUiModel.parse(read.nodes, offlineContext, previous.parsed)
        }
    }

    private fun validateIssued(kind: String?, action: Action, previous: Frame, current: Tree,
                               parsed: ParsedAppleUi): Validated {
        // A metadata-only extension below an unchanged first album page
        // can supply a fresh scrolling context. Never accept old play IDs
        // across that change. The returned page gets a new nonce.
        val extended = action.kind == "scroll" && current.window == previous.window &&
            previous.parsed.canAdvanceGrowingAlbum(parsed)
        if (current.window != previous.window || (!extended && !previous.parsed.sameControls(parsed))) {
            changed(kind ?: action.kind, action.path, previous, current, parsed)
        }
        if (previous.songQuery != null) songField(current, parsed, previous.songQuery)
        val path = if (extended) action.path else previous.parsed.livePath(parsed, action.path)
        require(when (action.kind) {
            "back" -> path == parsed.back
            "previous" -> path == parsed.previous
            "scroll" -> path == parsed.scroll
            "browse" -> parsed.rows.any { it.path == path && it.browsable }
            "play" -> if (action.button == null) parsed.rows.any { it.path == path && it.playable }
                else kind == "play" && offlineContext && AppleCovers.supported(this) &&
                    previous.controls?.get(action.button)?.path == path && previous.controls.matches(parsed, current.nodes)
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
            if (renewalState != "published" && renewalState != "check-only") last = null
            done(error)
            if (last != null) schedulePageCheck()
        }
        fun finish(error: String?, before: ParsedAppleUi? = null) {
            if (finished) return
            last = null
            // Only the callback *after* a successful performAction supplies
            // the validated page. A pre-click failure must remain terminal.
            val interrupted = error == "UI_TREE_CHANGED" && before != null
            val terminal = if (interrupted) ApplePageRefresh.UNCONFIRMED else error
            if ((error != null && !interrupted) || refresh == null || original == null || before == null ||
                !stillAuthorized() || (interrupted && !AppleCovers.supported(this))) {
                if (error != null && renewalState == "preparing") renewalState = "post:$error"
                else if (error == null && refresh != null) renewalState = "authority-changed"
                complete(terminal)
                return
            }
            if (interrupted) interruptedSelections++
            lateinit var operation: ApplePageRefresh<Tree, JSONObject>
            operation = ApplePageRefresh(before, original.window, SystemClock::elapsedRealtime,
                { delay, task -> main.postDelayed(task, delay) },
                { stillAuthorized() && readiness() == null },
                {
                    val current = tree()
                    // Header and owner are outside the song fingerprint.
                    // Require the same pair on both renewal observations.
                    val inFront = focused(current.window)
                    val child = original.first?.child
                    var empty = false
                    if (original.controls != null && AppleUiModel.postDispatchFailure(current.nodes) == null) {
                        empty = !interrupted && inFront && current.window == original.window && offlineContext &&
                            child != null && original.checkable() && AppleCovers.supported(this) &&
                            LibraryWake.permitted(this) && original.controls.matchesEmptyPlaylist(
                                before, current.nodes, child, original.positions)
                        if (!empty) require(original.controls.matches(
                            AppleUiModel.parse(current.nodes, offlineContext, before), current.nodes))
                    }
                    ApplePageRefresh.Sample(current, current.window, current.nodes, inFront, offlineContext, empty)
                },
                { current ->
                    val fresh = frame(current, original, renewed = true)
                    require(original.controls == fresh.controls) { "STALE_LIBRARY" }
                    val renewed = result(fresh, fresh.page)
                    val rows = renewed.getJSONArray("items")
                    JSONObject().put("previousRevision", revision)
                        .put("revision", renewed.getString("revision"))
                        .put("parent", renewed.getString("parent"))
                        .put("backId", renewed.getString("backId"))
                        .put("previousId", renewed.opt("previousId"))
                        .apply { for (button in ApplePlaylistControls.Button.entries)
                            if (renewed.has(button.key)) put(button.key, renewed.getString(button.key)) }
                        .put("itemIds", JSONArray().apply {
                            for (index in 0 until rows.length()) put(rows.getJSONObject(index).getString("id"))
                        })
                },
                { failure, renewal ->
                    if (operation.discardedRedraw) discardedRedraws++
                    renewalState = operation.status
                    renewalRedraws = operation.redraws
                    renewalLayout = operation.layout
                    if (renewal != null) {
                        if (interrupted) recoveredSelections++
                        refresh(renewal)
                    } else if (operation.status == "check-only" && failure == null && !interrupted &&
                        stillAuthorized() && offlineContext && focused(original.window) &&
                        LibraryWake.permitted(this) && AppleCovers.supported(this)) {
                        // The old IDs are spent. Retain the proof of the list, with no
                        // actions, until a new user gesture requests a checked read.
                        val token = UUID.randomUUID().toString()
                        last = original.copy(revision = token, actions = emptyMap(), checkOnly = true)
                        postPlayChecks++
                        refresh(JSONObject().put("previousRevision", revision).put("playlistCheckRevision", token))
                    }
                    complete(failure)
                })
            cancelOperation = { operation.cancel() }
            operation.start(error, observationFrame)
        }
        try {
            // The last issued frame may still describe a playing song even
            // though the user paused it. Use the exact validated pre-click
            // layout as the baseline. Keep the issued revision and collection.
            val (current, action, before) = validate(item, revision, "play")
            require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
            perform(current, action.path, "play", action.signature) { live ->
                if (action.button != null) {
                    require(last === original && live.windowId == current.window &&
                        live.packageName?.toString() == PACKAGE && live.isClickable &&
                        !live.isEditable && !live.isPassword && !live.isSelected &&
                        live.actionList.any { it.id == AccessibilityNodeInfo.ACTION_CLICK } &&
                        focused(current.window) && stillAuthorized()) { "STALE_LIBRARY" }
                }
            }
            val observation = UiPostDispatchCheck({ android.os.SystemClock.elapsedRealtime() },
                { delay, task -> main.postDelayed(task, delay) },
                { if (stillAuthorized()) readiness() else "AUTHORIZATION_DENIED" },
                {
                    observationFrame = null
                    val read = tree()
                    val dialog = AppleUiModel.postDispatchFailure(read.nodes)
                    if (dialog != null) renewalState = "dialog"
                    else if (refresh != null && original?.window == read.window && focused(read.window)) {
                        observationFrame = runCatching {
                            AppleUiModel.parse(read.nodes, offlineContext, before)
                        }.getOrNull()?.takeIf { before.canRenew(it) &&
                            original.controls?.matches(it, read.nodes) != false }
                    }
                    dialog
                }, { finish(it, before) })
            cancelOperation = observation::cancel
            observation.start()
        } catch (e: Exception) { finish(e.message ?: "UI_ACTION_FAILED") }
    }
    private fun focused(window: Int): Boolean {
        val views = windows
        return views.singleOrNull { it.id == window }?.isFocused == true &&
            UiWindowGuard.permits(window, views.map { UiWindow(it.id, it.type, it.layer, it.isActive, it.isFocused) })
    }

    private fun panel(tree: Tree): ApplePlayerPanel.View? {
        val track = HostService.instance?.sources?.currentAppleTrack() ?: return null
        return ApplePlayerPanel.inspect(tree.window, tree.nodes, track)
    }

    private fun stepBack(expected: ApplePlayerPanel.View, authorized: () -> Boolean) {
        // The second matching tree was just read on this thread. Back is global,
        // so recheck focus, live track and lease immediately before dispatch.
        require(HostService.instance?.sources?.currentAppleTrack()?.key == expected.track &&
            focused(expected.window) && readiness() == null && authorized()) { "UI_ACTION_INTERRUPTED" }
        val root = rootInActiveWindow
        require(root?.windowId == expected.window && root.packageName?.toString() == PACKAGE &&
            root.isVisibleToUser && !root.isPassword && !root.isEditable) { "UI_ACTION_INTERRUPTED" }
        require(performGlobalAction(GLOBAL_ACTION_BACK)) { "UI_ACTION_FAILED" }
    }

    fun readLyrics(track: AppleLyrics.Track, current: () -> Boolean, done: (AppleLyrics.Display?, String?) -> Unit) {
        if (busy) return done(null, "UI_BUSY")
        busy = true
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
                if (last != null) schedulePageCheck()
            }
        cancelOperation = operation::cancel
        operation.start()
    }

    // One read instead of walking back through every intervening viewport.
    // No song ID is accepted here. After validating the current viewport,
    // reopenFirst checks the full original page and issues fresh controls.
    fun firstPage(parent: String, revision: String, authorized: () -> Boolean, done: (JSONObject?, String?) -> Unit) {
        val playlist = parent == AppleSectionReturn.FIRST_PLAYLIST
        if (!playlist && parent != AppleSectionReturn.FIRST_SONGS) return done(null, "INVALID_ARGUMENT")
        pageIssue(parent, revision, false, 0)?.let { return done(null, it) }
        val issued = last ?: return done(null, "STALE_LIBRARY")
        val proof = issued.first ?: return done(null, "STALE_LIBRARY")
        if (!authorized() || readiness() != null) return done(null, "STALE_LIBRARY")
        val previous = issued.actions.entries.singleOrNull { it.value.kind == "previous" }
            ?: return done(null, "STALE_LIBRARY")
        val current = runCatching { validate(previous.key, revision, "previous").page }.getOrNull()
            ?: return done(null, "STALE_LIBRARY")
        if (playlist) {
            if (!proof.canReturnToPlaylist(issued.page, issued.parsed, current)) return done(null, "STALE_LIBRARY")
            return reopenFirst(issued, proof, issued.window, authorized, requireButtons = true, done = done)
        }
        if (!proof.canReturnToSongs(issued.page, issued.parsed, current)) return done(null, "STALE_LIBRARY")
        val before = issued.songRows()?.first()?.position
        reopenFirst(issued, proof, issued.window, authorized, walkBefore = before, done = done)
    }

    // Exists only on the stack of a single walk. A settled page may supply
    // the next scroll in the same callback. It never serves a later request.
    private class SongStep(val from: Frame, val justRead: Tree?) {
        val samples = AppleSongWalk.Settling()
        var confirmed: Tree? = null
    }

    // One read can walk at most three screens after a verified firstSongs
    // return. Check the live scroll control at each step. No song is clicked.
    fun walkSongs(parent: String, page: Int, revision: String, authorized: () -> Boolean,
                  done: (JSONObject?, String?) -> Unit) {
        pageIssue(parent, revision, false, page)?.let { return done(null, it) }
        val start = last ?: return done(null, "STALE_LIBRARY")
        val limit = start.walkBefore ?: return done(null, "STALE_LIBRARY")
        val target = AppleSongWalk.target(parent) ?: return done(null, "STALE_LIBRARY")
        val began = SystemClock.elapsedRealtime()
        val trail = JSONArray()
        fun elapsed() = SystemClock.elapsedRealtime() - began
        fun live() = elapsed() < AppleSongWalk.DEADLINE_MS && offlineContext && authorized() &&
            instance === this && LibraryWake.permitted(this) && AppleCovers.supported(this) &&
            readiness() == null && focused(start.window)
        fun fail(reason: String? = null) {
            last = null
            done(null, reason ?: "STALE_LIBRARY")
        }
        fun advance(from: Frame, before: List<AppleSongWalk.Row>, justRead: Tree? = null) {
            if (last !== from || !live() || from.page >= 10000) return fail()
            val scroll = from.actions.entries.singleOrNull { it.value.kind == "scroll" }?.key ?: return fail()
            val scrollStep = SongStep(from, justRead)
            browseInternal(scroll, from.page + 1, from.revision, ::live, step@{ result, issue ->
                val next = last
                if (issue != null || next == null || result == null || !live() ||
                    next.window != start.window || next.first !== start.first || next.collection != start.collection ||
                    next.page != from.page + 1 || next.revision == from.revision ||
                    result.optString("revision") != next.revision || result.optBoolean("atEnd") ||
                    result.optString("appleSection") != "Songs" || result.optString("appleLayout") != "tracks")
                    return@step fail(issue)
                val after = next.songRows() ?: return@step fail()
                if (!AppleSongWalk.advanced(before, after, target)) return@step fail()
                songScreens++
                if (AppleSongWalk.more(next.page, trail.length() + 1, after.last().position, target, elapsed())) {
                    trail.put(JSONArray().apply {
                        for (row in after) put(JSONArray().put(row.position).put(row.key))
                    })
                    advance(next, after, scrollStep.confirmed ?: return@step fail())
                } else {
                    if (after.last().position < target) {
                        last = next.copy(walkBefore = limit)
                        result.put("appleSongWalk", true)
                    }
                    songWalks++
                    done(result.put("appleSongTrail", trail), null)
                }
            }, null, start.window, songStep = scrollStep)
        }
        advance(start, start.songRows() ?: return fail())
    }

    // Only an outstanding, read-only previous-page request can enter this
    // recovery. Do not use the old previous control, or any old click target.
    fun returnToSection(item: String, revision: String, authorized: () -> Boolean,
                        done: (JSONObject?, String?) -> Unit) {
        val issued = last
        val proof = issued?.first
        if (busy || issued == null || proof == null || issued.revision != revision ||
            issued.actions[item]?.kind != "previous" || issued.page != 1 || !authorized() ||
            readiness() != null || !offlineContext) return done(null, "STALE_LIBRARY")
        val read = runCatching { tree() }.getOrNull()
        if (read == null || read.window == issued.window || !focused(read.window)) return done(null, "STALE_LIBRARY")
        // A scrolled list can hide its header. Use the previous description
        // solely to reject mismatches before navigating back to Downloaded.
        // Never issue controls from this comparison or infer the new header.
        val current = runCatching {
            AppleUiModel.parse(read.nodes, true, issued.parsed.takeIf { proof.child != null })
        }.getOrNull()
        if (current == null || !proof.acceptsOrigin(issued.actions[item]?.kind, issued.page, issued.parsed, current))
            return done(null, "STALE_LIBRARY")
        reopenFirst(issued, proof, read.window, authorized, done = done)
    }

    // The debug probe distinguishes a rejected request from a redraw during
    // the first or second read. Never store the playlist or the rejected nodes.
    internal fun preparingPlaylist() { lastPlaylistRead = "preparing" }

    // A deliberate tap starts with a read. Never retry PLAY_ITEM.
    fun checkPlaylist(revision: String, page: Int, authorized: () -> Boolean,
                      done: (JSONObject?, String?) -> Unit, waking: Boolean) {
        lastPlaylistRead = "checking"
        pageIssue(ApplePlaylistCheck.PARENT, revision, false, page)?.let { return done(null, it) }
        val issued = last ?: return done(null, "STALE_LIBRARY")
        val proof = issued.first ?: return done(null, "STALE_LIBRARY")
        val child = proof.child ?: return done(null, "STALE_LIBRARY")
        fun valid() = last === issued && offlineContext && authorized() && readiness() == null &&
            focused(issued.window)
        val observations = ApplePlaylistRead(waking && page == 1)
        var loading = false
        fun sample(stage: String): Pair<Tree, ApplePlaylistCheck>? {
            loading = false
            var status = "lost"
            var missingPrevious = false
            val result = runCatching {
                ApplePageRead.playlist(::valid, {
                    lastPartialRead = if (missingPrevious) "playlist-scroll" else "tree"
                    discardInterruptedRead(issued.window)
                }) {
                    val read = tree()
                    if (read.window != issued.window) {
                        status = "window"
                        return@playlist null
                    }
                    val check = child.inspectPlaylist(issued.parsed, read.nodes, issued.positions) {
                        if (!missingPrevious) loading = true
                    }
                    if (issued.checkOnly && check == ApplePlaylistCheck.EMPTY &&
                        issued.controls?.matchesEmptyPlaylist(issued.parsed, read.nodes, child, issued.positions) != true)
                        return@playlist null
                    if (missingPrevious && check != ApplePlaylistCheck.INTACT) {
                        status = "scroll-unresolved"
                        return@playlist null
                    }
                    if (check == null) {
                        status = ApplePlaylistCheck.rejectedLayout(issued.parsed, read.nodes)
                        if (page == 1 && ApplePlaylistCheck.missingPrevious(issued.parsed, read.nodes)) {
                            missingPrevious = true
                            error("UI_TREE_CHANGED")
                        }
                    }
                    check?.let { read to it }
                }
            }.onFailure {
                loading = false
                status = "unavailable"
            }.getOrNull()
            if (missingPrevious && result != null) settledPlaylistReads++
            lastPlaylistRead = "$stage-" + (result?.second?.name ?: status)
            return result
        }
        fun finish(read: Tree) {
            if (!valid()) return done(null, "STALE_LIBRARY")
            val fresh = frame(read, issued)
            if (issued.checkOnly && fresh.controls != issued.controls) {
                last = null
                return done(null, "STALE_LIBRARY")
            }
            done(result(fresh, page).put("appleLayout", "tracks"), null)
        }
        fun observe() {
            val first = observations.first
            val stage = first?.let { "after-${it.name}" } ?: if (observations.waited) "settled" else "first"
            val sample = sample(stage)
            if (!valid()) return done(null, "STALE_LIBRARY")
            if (first == null && sample != null) playlistChecks++
            when (observations.observe(sample?.second, loading)) {
                ApplePlaylistRead.Step.REJECT -> return done(null, "STALE_LIBRARY")
                ApplePlaylistRead.Step.WAIT, ApplePlaylistRead.Step.CONFIRM -> {
                    if (loading) playlistRedraws++
                    busy = true
                    var cancelled = false
                    cancelOperation = {
                        cancelled = true
                        busy = false
                        cancelOperation = null
                        done(null, it)
                    }
                    main.postDelayed({
                        if (cancelled) return@postDelayed
                        busy = false
                        cancelOperation = null
                        observe()
                    }, if (loading) 300 else 200)
                    return
                }
                ApplePlaylistRead.Step.ACCEPT -> Unit
            }
            val (read, check) = sample ?: return done(null, "STALE_LIBRARY")
            when (check) {
                ApplePlaylistCheck.INTACT -> finish(read)
                ApplePlaylistCheck.EMPTY -> {
                    emptyPlaylists++
                    reopenFirst(issued, proof, issued.window, authorized, restoreComplete = page == 1,
                        requireButtons = issued.checkOnly, done = done)
                }
                ApplePlaylistCheck.FIRST_PAGE, ApplePlaylistCheck.SEARCH_HEADER, ApplePlaylistCheck.OFFSET_HEADER -> {
                    if (page != 1) return done(null, "STALE_LIBRARY")
                    playlistTopReturns++
                    lastPlaylistView = check.name
                    browseInternal(ApplePlaylistCheck.PARENT, page, revision, {
                        offlineContext && authorized() && readiness() == null && focused(issued.window)
                    }, done, null, issued.window, resumePlaylist = check)
                }
            }
        }
        observe()
    }

    private fun reopenFirst(issued: Frame, proof: AppleSectionReturn, window: Int,
                            authorized: () -> Boolean, restoreComplete: Boolean = false, walkBefore: Int? = null,
                            requireButtons: Boolean = false,
                            done: (JSONObject?, String?) -> Unit) {
        val revision = issued.revision
        val collection = issued.collection
        val deadline = SystemClock.elapsedRealtime() + 8100L
        val live = { SystemClock.elapsedRealtime() < deadline && authorized() && readiness() == null && focused(window) }
        if (last !== issued || !live()) return done(null, "STALE_LIBRARY")
        fun fail(reason: String?) {
            last = null
            done(null, reason ?: "STALE_LIBRARY")
        }
        fun freshPage(value: JSONObject?, page: Int = 0) = last?.takeIf {
            value != null && it.window == window && it.page == page && it.collection != collection &&
                it.revision != revision && it.revision == value.optString("revision") && live()
        }
        fun publish(fresh: Frame, value: JSONObject) {
            val before = walkBefore?.takeIf { limit ->
                fresh.songRows()?.last()?.position?.let { it < limit } == true
            }
            last = fresh.copy(collection = collection, walkBefore = before)
            if (before != null) value.put("appleSongWalk", true)
            if (proof.child == null) sectionReturns++ else collectionReturns++
            done(value.put("collectionId", collection), null)
        }
        // A short playlist may need one scroll before the footer and final
        // rows are visible. Only use the newly issued scroll control. The
        // original first page and the full list must independently match.
        fun restoreLastPage(first: Frame) {
            val scroll = first.actions.entries.singleOrNull { it.value.kind == "scroll" }?.key
                ?: return fail(null)
            browseInternal(scroll, 1, first.revision, live, { value, issue ->
                val full = freshPage(value, 1)
                if (issue == null && value != null && full != null && full.collection == first.collection &&
                    full.checkable() && (!issued.checkOnly || full.controls == issued.controls) &&
                    proof.child?.restored(issued.parsed, full.parsed, full.positions) == true)
                    publish(full, value)
                else fail(issue)
            }, null, window)
        }
        // Re-enter through Downloaded and match every folder on page zero.
        // If the requested page is a child, use only its new browse control,
        // then check its complete visible header, sequence and initial rows.
        browseInternal("apple-downloads:" + proof.section, 0, null, live, section@{ value, reason ->
            val fresh = freshPage(value)
            if (reason != null || value == null || fresh == null || !proof.matches(fresh.parsed, fresh.positions))
                return@section fail(reason)
            val child = proof.child ?: return@section publish(fresh, value)
            val folder = fresh.parsed.rows.getOrNull(child.index)?.takeIf { it.browsable && !it.playable }
                ?: return@section fail(null)
            val newId = fresh.actions.entries.singleOrNull {
                it.value.path == folder.path && it.value.kind == "browse"
            }?.key ?: return@section fail(null)
            browseInternal(newId, 0, fresh.revision, live, { rows, error ->
                val reopened = freshPage(rows)
                if (error != null || rows == null || reopened == null || !child.matches(reopened.first?.child))
                    fail(error)
                else if (requireButtons && (reopened.controls == null || reopened.controls != issued.opening))
                    fail(null)
                else if (restoreComplete) restoreLastPage(reopened)
                else publish(reopened, rows)
            }, null, window)
        }, null, window)
    }

    fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean,
               done: (JSONObject?, String?) -> Unit, known: Set<String>? = null, onFirstReturn: (() -> Unit)? = null,
               waking: Boolean = false, gridReturn: Boolean = false, songQuery: String? = null) =
        browseInternal(parent, page, revision, stillAuthorized, done, known, null, onFirstReturn, waking, gridReturn,
            songQuery = songQuery)

    private fun browseInternal(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean,
                               done: (JSONObject?, String?) -> Unit, known: Set<String>?, returnWindow: Int?,
                               onFirstReturn: (() -> Unit)? = null, waking: Boolean = false, gridReturn: Boolean = false,
                               resumePlaylist: ApplePlaylistCheck? = null, songStep: SongStep? = null, songQuery: String? = null) {
        if (busy) { done(null, "UI_BUSY"); return }
        busy = true
        var finished = false
        fun finish(value: JSONObject?, error: String?) {
            if (finished) return
            finished = true
            busy = false
            cancelOperation = null
            if (error != null) last = null
            done(value, error)
            if (last != null) schedulePageCheck()
        }
        cancelOperation = { finish(null, it) }
        val section = parent?.takeIf { it.startsWith("apple-downloads:") }?.substringAfter(':')
        val openedAt = SystemClock.elapsedRealtime()
        var deadline = openedAt + when {
            section == null -> 6000
            onFirstReturn != null -> 9000
            else -> 7900
        }
        val panels = ApplePlayerPanel.Navigation()
        val top = AppleLibraryTop()
        // Diagnostic durations only. No track metadata or action IDs.
        fun mark(stage: String) {
            if (section != null || parent == null)
                lastNavigation.put(stage, SystemClock.elapsedRealtime() - openedAt)
        }
        var continued: Frame? = null
        var discRead: AppleDiscHeader? = null
        var started = SystemClock.uptimeMillis()
        fun send(read: Tree, value: Frame, end: Boolean = false) {
            require(stillAuthorized() && last === value) { "STALE_LIBRARY" }
            if (resumePlaylist != null) {
                val issued = continued ?: error("STALE_LIBRARY")
                val child = issued.first?.child ?: error("STALE_LIBRARY")
                if (end || value.window != returnWindow || value.page != 1 ||
                    value.collection != issued.collection || value.revision == issued.revision ||
                    !value.checkable() || issued.checkOnly && value.controls != issued.controls ||
                    !child.restored(issued.parsed, value.parsed, value.positions) ||
                    child.inspectPlaylist(issued.parsed, read.nodes, value.positions) != ApplePlaylistCheck.INTACT)
                    return finish(null, "STALE_LIBRARY")
                collectionReturns++
            }
            mark("rowsMs")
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
                value.searchable -> "tracks"
                librarySection == "Playlists" -> "playlists"
                librarySection == "Artists" -> "artists"
                read.nodes.any { it.className == "android.widget.GridView" && it.id == "$PACKAGE:id/library_details_list" } -> "albums"
                parsed.rows.any { it.playable } && parsed.rows.none { it.browsable } -> "tracks"
                else -> "list"
            }
            payload.put("appleLayout", layout)
            // A cold-start page can only be reached again if both its
            // Downloaded origin and this exact backward step were verified.
            if (value.first != null && page == 1 && parsed.previous != null &&
                value.first.acceptsOrigin("previous", page, parsed, parsed))
                payload.put("appleCanRetrace", true)
            if (!end && layout == "tracks" && librarySection == null && value.mayReturnToPlaylist() &&
                LibraryWake.permitted(this) && AppleCovers.supported(this))
                payload.put("appleFirstPlaylist", true)
            if (librarySection == "Songs" && layout == "tracks" && value.mayReturnToSongs() &&
                LibraryWake.permitted(this) && AppleCovers.supported(this))
                payload.put("appleFirstSongs", true)
            if (layout == "tracks" && parsed.collectionSize != null && !parsed.playlist) {
                payload.put("albumTracks", true)
                parsed.trackNumbers.forEachIndexed { i, number ->
                    number?.toIntOrNull()?.let { payload.getJSONArray("items").getJSONObject(i).put("trackNumber", it) }
                }
            }
            val elapsed = SystemClock.elapsedRealtime() - openedAt
            val skipPreviews = ApplePreviewBudget.skipAfterNavigation(elapsed,
                returning = panels.started || top.started, gridReturn = gridReturn && section != null,
                search = songQuery != null)
            val plan = if (known != null && !end && !parsed.downloadedRoot && !skipPreviews) runCatching {
                AppleCovers.plan(this, read.window, parsed, read.nodes, read.bounds)
            }.getOrNull().orEmpty() else emptyList()
            // Counts only for the local developer diagnostic. Never persist
            // cover pixels, keys, names or contents of a phone cache.
            lastPreviews = JSONObject().put("requested", known != null).put("known", known?.size ?: 0)
                .put("gridReturn", gridReturn).put("navigationMs", elapsed)
                .put("planned", plan.size).put("status", if (skipPreviews) "navigation" else "skipped")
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
            val value = frame(read, continued, started, page, section, parent)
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
                if (songStep != null && last !== songStep.from) return finish(null, "STALE_LIBRARY")
                val current = tree()
                if (songStep != null) {
                    songReadCount++
                    songReadMs += lastReadMs
                    if (current.window != returnWindow) return finish(null, "STALE_LIBRARY")
                }
                val parsed = AppleUiModel.parse(current.nodes, offlineContext, continued?.parsed)
                // Apple can publish the header several times while the first
                // real rows are still loading. It isn't a usable scroll page.
                if (parsed.fingerprint != before && (parsed.rows.isNotEmpty() || parsed.scroll == null && !parsed.playlist)) {
                    val now = android.os.SystemClock.elapsedRealtime()
                    val settled = if (songStep != null) {
                        val positions = scrollReport?.positions(current.nodes, current.window, started).orEmpty()
                        if (AppleSongWalk.rows(parsed, positions, page) == null) {
                            songStep.samples.reset()
                            false
                        } else songStep.samples.ready(parsed, positions, now)
                    } else if (settlingFingerprint != parsed.fingerprint) {
                        settlingFingerprint = parsed.fingerprint; settlingSince = now
                        false
                    } else now - settlingSince >= when {
                        parsed.visibleAlbumFingerprint != null && continued == null -> 1050L
                        parsed.playlist && !parsed.hiddenTitle -> 720L
                        else -> 450L
                    }
                    if (settled) {
                        discRead?.let { proof ->
                            val top = continued ?: return finish(null, "STALE_LIBRARY")
                            if (current.window != top.window || !focused(top.window) ||
                                !proof.joined(top.parsed, parsed, current.nodes))
                                return finish(null, "STALE_LIBRARY")
                            discJoins++
                        }
                        songStep?.confirmed = current
                        send(current, frame(current, continued, started, page, section, parent,
                            initialScroll = returnWindow == null, parsed = parsed))
                        return
                    }
                } else {
                    settlingFingerprint = null
                    songStep?.samples?.reset()
                }
                if (SystemClock.elapsedRealtime() >= deadline) {
                    if (songStep == null && discRead == null && parent?.endsWith(":scroll") == true) publish(true)
                    else finish(null, "UI_ACTION_TIMEOUT")
                    return
                }
                val delay = songStep?.samples?.delayMs(SystemClock.elapsedRealtime(), lastReadMs) ?: 150L
                main.postDelayed({ waitChanged(before) }, delay)
            } catch (e: Exception) {
                // A transitioning window can be read again. Lost readiness is terminal and
                // must retain its actionable error rather than waiting out the UI deadline.
                val error = e.message ?: "UI_UNEXPECTED_SCREEN"
                if (error in setOf("UI_FOREGROUND_REQUIRED", "UI_UNEXPECTED_SCREEN", "UI_DOWNLOADED_CONTEXT_REQUIRED", "STALE_LIBRARY", "UI_TREE_CHANGED") && android.os.SystemClock.elapsedRealtime() < deadline) {
                    settlingFingerprint = null
                    songStep?.samples?.reset()
                    main.postDelayed({ waitChanged(before) }, 150)
                } else finish(null, error)
            }
        }
        var rootSteps = 0
        var navigation = AppleRootNavigation()
        val modernRoot = (parent == null || section != null) && AppleCovers.supported(this)
        var rootScrolls = 0
        var rootClicks = 0
        var preflightWaits = 0
        var staleLookups = 0
        var openingWindow: Int? = null
        var returnedWindow: Int? = null
        var reachedTabs = false
        fun seekTop(current: Tree, view: AppleLibraryTop.View) {
            if (!focused(current.window)) { top.resetSample(); return }
            if (!top.ready(view, SystemClock.elapsedRealtime())) return
            val live = liveControl(current, view.path)
            val actions = live.actionList.map { it.id }
            require(live.windowId == view.window && live.packageName?.toString() == PACKAGE &&
                !live.isClickable && !live.isEditable && !live.isPassword &&
                AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD in actions && focused(view.window)) { "STALE_LIBRARY" }
            val position = AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_TO_POSITION.id
            val jump = position in actions
            require(!finished && stillAuthorized()) { "AUTHORIZATION_DENIED" }
            require(SystemClock.elapsedRealtime() < deadline) { "UI_ACTION_TIMEOUT" }
            navigation.reachedLibraryGrid()
            top.sent(view, jump)
            if (section != null) deadline = openedAt + top.sectionLimitMs(gridReturn)
            lastNavigation.put("gridReturn", gridReturn)
            mark("scroll${++rootScrolls}Ms")
            // No clicks. Even a false return must be followed by a different,
            // stable viewport before any further step can be considered.
            val accepted = if (jump) live.performAction(position, android.os.Bundle().apply {
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_ROW_INT, 0)
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_COLUMN_INT, 0)
            }) else live.performAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD)
            lastNavigation.put("scrollToPosition", jump).put("scrollAccepted", accepted)
        }
        fun navigateRoot(current: Tree, control: UiNode, action: AppleRootNavigation.Action, parsed: ParsedAppleUi?): Boolean {
            if (modernRoot && !navigation.ready(current.window, action, control, parsed,
                    focused(current.window), SystemClock.elapsedRealtime())) {
                lastNavigation.put("preflightWaits", ++preflightWaits)
                return false
            }
            val back = action == AppleRootNavigation.Action.BACK
            var issued = false
            try {
                perform(current, control.path, if (back) "back" else "browse") { live ->
                    require(live.isClickable && live.windowId == current.window &&
                        live.packageName?.toString() == PACKAGE) { "STALE_LIBRARY" }
                    // Both the toolbar button and the Downloaded shortcut can
                    // be anonymous clickable containers. Recheck the label at
                    // the moment of dispatch, especially after a grid scroll.
                    val shortcut = action == AppleRootNavigation.Action.DOWNLOADS
                    if (modernRoot && (back && control.description.isEmpty() || shortcut)) {
                        val label = current.nodes.singleOrNull {
                            it.parent == control.path && if (back) it.description == "Navigate up."
                            else it.id == "library_categories-Downloaded" && it.text == "Downloaded"
                        }
                            ?: error("STALE_LIBRARY")
                        val child = live.getChild(label.path.substringAfterLast('.').toInt())
                        require(child != null && child.isVisibleToUser && child.windowId == current.window &&
                            child.packageName?.toString() == PACKAGE && child.className?.toString() == label.className &&
                            child.viewIdResourceName.orEmpty() == label.id && child.text?.toString().orEmpty() == label.text &&
                            child.contentDescription?.toString().orEmpty() == label.description) { "STALE_LIBRARY" }
                    }
                    require(!modernRoot || focused(current.window)) { "STALE_LIBRARY" }
                    require(!finished && stillAuthorized()) { "AUTHORIZATION_DENIED" }
                    require(SystemClock.elapsedRealtime() < deadline) { "UI_ACTION_TIMEOUT" }
                    // Only now has resolution succeeded. A stale lookup must
                    // never leave us waiting for a click that was not sent.
                    navigation.started(action, parsed)
                    issued = true
                    mark("root${++rootClicks}${action.name}Ms")
                }
            } catch (e: Exception) {
                if (!issued) {
                    if (e.message in setOf("UI_FOREGROUND_REQUIRED", "STALE_LIBRARY", "UI_TREE_CHANGED"))
                        lastNavigation.put("staleLookups", ++staleLookups)
                    throw e
                }
                // Navigation can report false after its destination starts to
                // appear. Observe that destination, never click the action again.
                // This applies only to read-only root navigation, never playback.
                if (e.message != "UI_ACTION_FAILED") throw e
            }
            return true
        }
        fun root() {
            if (finished) return
            if (!stillAuthorized()) { finish(null, "AUTHORIZATION_DENIED"); return }
            // Each distinct grid scroll needs an extra confirmation sample.
            if (SystemClock.elapsedRealtime() >= deadline || rootSteps++ > 20 + rootScrolls) {
                finish(null, if (lastActionFailure != null) "UI_ACTION_FAILED" else "UI_SETUP_REQUIRED")
                return
            }
            try {
                val current = tree()
                if (openingWindow == null && !top.sameWindow(current.window)) return finish(null, "UI_ACTION_INTERRUPTED")
                if (returnWindow != null && (current.window != returnWindow ||
                        AppleUiModel.libraryTab(current.nodes)?.selected != true || !stillAuthorized()))
                    return finish(null, "STALE_LIBRARY")
                AppleUiModel.postDispatchFailure(current.nodes)?.let { finish(null, it); return }
                if (openingWindow != null) {
                    // Accept only the Downloaded root again. A new window never
                    // inherits the old offline context or any previous actions.
                    val check = AppleUiModel.parse(current.nodes, false)
                    if (!check.downloadedRoot || !focused(current.window) || !LibraryWake.permitted(this) ||
                        (returnedWindow != null && current.window != returnedWindow))
                        return finish(null, "UI_ACTION_INTERRUPTED")
                    returnedWindow = current.window
                }
                if (AppleUiModel.libraryTab(current.nodes) != null) {
                    if (!panels.sameWindow(current.window)) return finish(null, "UI_ACTION_INTERRUPTED")
                    reachedTabs = true
                } else if (!reachedTabs && AppleCovers.supported(this)) {
                    if (!panels.sameWindow(current.window)) return finish(null, "UI_ACTION_INTERRUPTED")
                    val view = panel(current)
                    if (view == null) panels.resetSample()
                    else if (panels.ready(view, SystemClock.elapsedRealtime())) {
                        stepBack(view) { !finished && stillAuthorized() && SystemClock.elapsedRealtime() < deadline }
                        panels.sent(view)
                        if (view.scrolled != null) lastNavigation.put("scrolledLibraryBehindPanel", true)
                        mark("back${++panelSteps}Ms")
                    }
                    main.postDelayed({ root() }, 205)
                    return
                }
                val downloaded = AppleUiModel.downloaded(current.nodes)
                // A fresh root request can start several levels deep. These rows are used
                // only to tell when Back has settled. Publish still requires the real
                // Downloaded marker and re-parses before issuing any action IDs.
                val parsed = runCatching { AppleUiModel.parse(current.nodes, true) }.getOrNull()
                if (modernRoot && returnWindow == null && openingWindow == null && navigation.canSeekLibraryTop) {
                    val tab = AppleUiModel.libraryTab(current.nodes)
                    if (top.started && (parsed != null && downloaded == null || tab?.selected == false))
                        return finish(null, "UI_ACTION_INTERRUPTED")
                    if (downloaded == null && parsed == null) {
                        val grid = AppleLibraryTop.inspect(current.window, current.nodes)
                        if (grid != null || top.started) {
                            navigation.resetSample()
                            if (grid != null) seekTop(current, grid) else top.resetSample()
                            main.postDelayed({ root() }, 200)
                            return
                        }
                    }
                }
                top.resetSample()
                when (navigation.observe(parsed, downloaded != null, android.os.SystemClock.elapsedRealtime())) {
                    AppleRootNavigation.Decision.WAIT -> { rootNavigationWaits++; main.postDelayed({ root() }, 250); return }
                    AppleRootNavigation.Decision.PUBLISH -> {
                        if (section == null) { publish(requireRoot = true); return }
                        require(parsed?.downloadedRoot == true && stillAuthorized()) { "STALE_LIBRARY" }
                        val row = parsed.rows.singleOrNull { it.title == section && it.browsable && !it.playable }
                            ?: error("UNSUPPORTED_CAPABILITY")
                        if (onFirstReturn != null && openingWindow == null && returnWindow == null &&
                            !panels.started && focused(current.window) && LibraryWake.permitted(this) &&
                            SystemClock.elapsedRealtime() - openedAt < 4500) {
                            // Apple Music 7.1 recreates its Activity on the first
                            // return from the background after a cold launch.
                            // Let this happen before issuing any playable IDs.
                            openingWindow = current.window
                            offlineContext = false
                            navigation = AppleRootNavigation()
                            mark("openingMs")
                            LibraryWake.openingApple(this, {
                                !finished && stillAuthorized() && readiness() == null &&
                                    SystemClock.elapsedRealtime() < deadline
                            }) { issue ->
                                if (issue != null) finish(null, issue)
                                else main.postDelayed({ root() }, 560)
                            }
                            return
                        }
                        if (openingWindow != null && current.window != openingWindow) {
                            mark("recreatedMs")
                            onFirstReturn?.invoke()
                        }
                        val control = current.nodes.single { it.path == row.path }
                        offlineContext = true
                        mark("sectionMs")
                        started = SystemClock.uptimeMillis()
                        perform(current, row.path, "browse", signature(control))
                        main.postDelayed({ waitChanged(parsed.fingerprint) }, 200)
                        return
                    }
                    AppleRootNavigation.Decision.NAVIGATE -> Unit
                }
                if (downloaded != null && AppleUiModel.libraryTab(current.nodes)?.selected == true) {
                    val action = AppleUiModel.clickable(current.nodes, downloaded) ?: error("UI_ACTION_FAILED")
                    if (navigateRoot(current, action, AppleRootNavigation.Action.DOWNLOADS, parsed)) offlineContext = true
                    main.postDelayed({ root() }, 250); return
                }
                val back = AppleUiModel.back(current.nodes)
                if (back != null && AppleUiModel.libraryTab(current.nodes)?.selected == true) {
                    navigateRoot(current, back, AppleRootNavigation.Action.BACK, parsed)
                    main.postDelayed({ root() }, 250); return
                }
                val tab = AppleUiModel.libraryTab(current.nodes)
                if (tab == null) { navigation.resetSample(); main.postDelayed({ root() }, 250); return }
                if (AppleUiModel.libraryTabNeedsSettling(current.nodes)) {
                    navigation.resetSample()
                    rootSettlingWaits++
                    main.postDelayed({ root() }, 250); return
                }
                val action = AppleUiModel.clickable(current.nodes, tab) ?: error("UI_ACTION_FAILED")
                navigateRoot(current, action, AppleRootNavigation.Action.LIBRARY, parsed); main.postDelayed({ root() }, 250)
            } catch (e: Exception) {
                navigation.resetSample()
                panels.resetSample()
                top.resetSample()
                if (e.message in setOf("UI_FOREGROUND_REQUIRED", "STALE_LIBRARY", "UI_TREE_CHANGED")) {
                    if (e.message == "UI_FOREGROUND_REQUIRED" && (panels.started || top.started || returnWindow != null || openingWindow != null)) {
                        finish(null, "UI_ACTION_INTERRUPTED")
                        return
                    }
                    if (e.message == "UI_FOREGROUND_REQUIRED" && rootSteps == 1) {
                        val intent = packageManager.getLaunchIntentForPackage(PACKAGE) ?: return finish(null, "MISSING_SOURCE")
                        startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
                        mark("launchMs")
                    }
                    main.postDelayed({ root() }, 250)
                } else finish(null, e.message ?: "UI_UNEXPECTED_SCREEN")
            }
        }
        try {
            readiness()?.let { error(it) }
            if (parent == AppleSongSearch.PARENT || songQuery != null) {
                require(AppleSongSearch.validRequest(parent, page, revision, songQuery,
                    LibraryWake.permitted(this) && AppleCovers.supported(this))) { "INVALID_ARGUMENT" }
                return filterSongs(revision!!, songQuery!!, { !finished && stillAuthorized() },
                    { read, value -> send(read, value) }, { finish(null, it) })
            }
            // The playlist is still visible. Resolve a fresh scroll control
            // from this same window. No intermediate row is exposed to the
            // phone, and a failed scroll never triggers a second action.
            if (resumePlaylist != null) {
                val issued = last ?: error("STALE_LIBRARY")
                val child = issued.first?.child ?: error("STALE_LIBRARY")
                require(parent == ApplePlaylistCheck.PARENT && issued.revision == revision &&
                    issued.window == returnWindow && page == 1 && issued.page == page &&
                    issued.mayCheckPlaylist() && stillAuthorized()) { "STALE_LIBRARY" }
                val current = tree()
                require(current.window == returnWindow &&
                    child.inspectPlaylist(issued.parsed, current.nodes, issued.positions) == resumePlaylist
                ) { "STALE_LIBRARY" }
                val topPage = AppleUiModel.parse(current.nodes, true, issued.parsed)
                val path = topPage.scroll ?: error("STALE_LIBRARY")
                require(path == issued.parsed.previous && topPage.playlist && topPage.rows.isNotEmpty() &&
                    resumePlaylist != ApplePlaylistCheck.INTACT && resumePlaylist != ApplePlaylistCheck.EMPTY
                ) { "STALE_LIBRARY" }
                continued = issued
                perform(current, path, "scroll") { live ->
                    require(!finished && last === issued && stillAuthorized() && live.windowId == issued.window &&
                        live.packageName?.toString() == PACKAGE && !live.isClickable && !live.isEditable && !live.isPassword &&
                        live.actionList.any { it.id == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD }) { "STALE_LIBRARY" }
                    started = SystemClock.uptimeMillis()
                }
                playlistScrolls++
                main.postDelayed({ waitChanged(topPage.fingerprint) }, 200)
                return
            }
            if (parent == null || section != null) {
                require(section == null || (section in setOf("Playlists", "Albums", "Artists", "Songs") &&
                    page == 0 && AppleCovers.supported(this))) { "INVALID_ARGUMENT" }
                offlineContext = false; last = null; lastActionFailure = null
                rootSettlingWaits = 0; rootNavigationWaits = 0; panelSteps = 0
                lastNavigation = JSONObject()
                root()
            } else {
                var sample: Tree? = null
                val (current, action) = try {
                    if (songStep?.justRead != null) {
                        val from = songStep.from
                        val scroll = from.actions[parent] ?: error("EXPIRED_ITEM")
                        require(last === from && from.revision == revision && from.window == returnWindow &&
                            songStep.justRead.window == from.window && page == from.page + 1 &&
                            scroll.kind == "scroll" && scroll.path == from.parsed.scroll &&
                            stillAuthorized()) { "STALE_LIBRARY" }
                        songScrollReuses++
                        Validated(songStep.justRead, scroll, from.parsed)
                    } else validate(parent, revision.orEmpty(), observe = { sample = it })
                } catch (error: Exception) {
                    val issued = last ?: throw error
                    val proof = issued.first ?: throw error
                    val read = sample ?: throw error
                    if (issued.revision != revision || returnWindow != null || read.window != issued.window ||
                        !offlineContext || last !== issued) throw error
                    fun allowed() = instance === this && stillAuthorized() && LibraryWake.permitted(this) &&
                        AppleCovers.supported(this) && readiness() == null && focused(issued.window)
                    val kind = issued.actions[parent]?.kind
                    if (issued.surface == ApplePageVisibility.Surface.COMPOSE_PAGE && allowed()) {
                        val disc = proof.child?.disc ?: throw error
                        val top = disc.shifted(kind, issued.page, page, error.message, issued.parsed, read.nodes)
                            ?: throw error
                        // Use only the newly read list. Retire all old actions and
                        // the original first-page proof, which no longer matches.
                        val path = top.scroll ?: throw error
                        continued = issued.copy(parsed = top, actions = emptyMap(), first = null)
                        discRead = disc
                        perform(read, path, "scroll") { live ->
                            require(!finished && last === issued && allowed() && live.windowId == issued.window &&
                                live.packageName?.toString() == PACKAGE && !live.isClickable && !live.isEditable &&
                                !live.isPassword && live.collectionInfo?.rowCount == top.collectionSize &&
                                live.actionList.any { it.id == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD } &&
                                live.actionList.none { it.id == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD }
                            ) { "STALE_LIBRARY" }
                            started = SystemClock.uptimeMillis()
                        }
                        discScrolls++
                        main.postDelayed({ waitChanged(top.fingerprint) }, 200)
                        return
                    }
                    if (issued.surface != ApplePageVisibility.Surface.PLAYLIST) throw error
                    val check = ApplePlaylistReturn.start(waking, kind, issued.page,
                        page, error.message, proof.child, issued.parsed) ?: throw error
                    previousChecks++
                    fun verify(current: Tree?) {
                        if (finished) return
                        if (current?.window != issued.window || !offlineContext || last !== issued || !allowed() ||
                            SystemClock.elapsedRealtime() >= deadline) return finish(null, "STALE_LIBRARY")
                        when (check.observe(current.nodes)) {
                            ApplePlaylistReturn.Step.REJECT -> finish(null, error.message)
                            ApplePlaylistReturn.Step.READ -> main.postDelayed({
                                if (!finished) verify(runCatching {
                                    if (last === issued && allowed()) tree() else null
                                }.getOrNull())
                            }, 220)
                            ApplePlaylistReturn.Step.REOPEN -> {
                                if (check.empty) emptyPlaylists++
                                busy = false
                                cancelOperation = null
                                reopenFirst(issued, proof, issued.window, ::allowed) { value, issue ->
                                    if (issue == null && value != null) previousReturns++
                                    finish(value, issue)
                                }
                            }
                        }
                    }
                    verify(read)
                    return
                }
                require(action.kind in setOf("browse", "back", "scroll", "previous")) { "UNSUPPORTED_CAPABILITY" }
                if (action.kind == "scroll" || action.kind == "previous") continued = last
                started = SystemClock.uptimeMillis()
                val before = last!!.parsed.fingerprint
                require(stillAuthorized()) { "AUTHORIZATION_DENIED" }
                val previewScroll = continued?.let { frame ->
                    known != null && songStep == null && returnWindow == null &&
                        (frame.searchable || frame.parsed.playlist || frame.parsed.title == "Playlists") &&
                        AppleCovers.enabled(this) && AppleCovers.supported(this)
                } == true
                perform(current, action.path, action.kind, action.signature, previewScroll) { live ->
                    if (songStep != null) {
                        require(!finished && last === songStep.from && action.kind == "scroll" &&
                            live.windowId == returnWindow && live.packageName?.toString() == PACKAGE &&
                            !live.isClickable && !live.isEditable && !live.isPassword &&
                            live.actionList.any { it.id == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD } &&
                            stillAuthorized()) { "STALE_LIBRARY" }
                        started = SystemClock.uptimeMillis()
                    }
                }
                main.postDelayed({ waitChanged(before) }, 200)
            }
        } catch (e: Exception) { finish(null, e.message ?: "UI_UNEXPECTED_SCREEN") }
    }
}
