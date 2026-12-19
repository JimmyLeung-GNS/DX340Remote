package org.dx340.remote.sources

/** Coordinates read-only root navigation; never admits an item or issues an action. */
class AppleRootNavigation {
    enum class Action { DOWNLOADS, BACK, LIBRARY }
    enum class Decision { WAIT, NAVIGATE, PUBLISH }
    private data class Context(val root: Boolean, val mainLibrary: Boolean, val title: String, val rows: List<UiRow>)
    private var pending: Action? = null
    private var origin: Context? = null
    private var candidate: Context? = null
    private var since = 0L
    private var rootSeen = false
    // Returning via the Library tab can reveal a grid with the Downloaded
    // shortcut off screen. Never scroll during a pending Back or Downloads.
    val canSeekLibraryTop get() = !rootSeen && (pending == null || pending == Action.LIBRARY)
    /** Called only after the main Library grid has passed both focused reads
     * and live resolution. That proves the tab transition, never Downloaded. */
    fun reachedLibraryGrid() {
        check(canSeekLibraryTop)
        pending = null
        candidate = null
        origin = null
        resetSample()
    }
    // On resume, Compose can expose the previous album before its toolbar can
    // receive input. Check the same control in two focused reads. A destination
    // that passed stable() below has already had a longer settling interval.
    private data class Control(val window: Int, val action: Action, val node: UiNode, val title: String?)
    private var first: Control? = null
    private var firstAt = 0L
    private var requireSample = true

    fun resetSample() {
        first = null
        requireSample = true
    }

    fun ready(window: Int, action: Action, node: UiNode, page: ParsedAppleUi?, focused: Boolean, now: Long): Boolean {
        if (!focused || !node.enabled || !node.clickable || pending != null || rootSeen) {
            resetSample()
            return false
        }
        if (!requireSample) return true
        val next = Control(window, action, node, page?.title)
        if (first != next || now < firstAt) {
            first = next
            firstAt = now
            return false
        }
        return now - firstAt >= 180
    }
    // Paths/fingerprints still bind actual actions in the service. They are not
    // evidence that a navigation destination changed while a toolbar animates.
    private fun context(page: ParsedAppleUi?, downloadedEntry: Boolean): Context? = when {
        page?.downloadedRoot == true -> Context(true, false, page.title, page.rows.map { it.copy(path = "") })
        downloadedEntry -> Context(false, true, "", emptyList())
        page != null -> Context(false, false, page.title, page.rows.map { it.copy(path = "") })
        else -> null
    }
    private fun stable(value: Context, now: Long): Boolean {
        if (candidate != value || now < since) { candidate = value; since = now; return false }
        return now - since >= 450
    }
    /** Call at dispatch, after live resolution. Even a rejected click may have navigated. */
    fun started(action: Action, page: ParsedAppleUi?) {
        check(pending == null && !rootSeen)
        first = null
        requireSample = false
        pending = action; origin = context(page, false); candidate = null; rootSeen = false
    }
    fun observe(page: ParsedAppleUi?, downloadedEntry: Boolean, now: Long): Decision {
        val current = context(page, downloadedEntry)
        if (page?.downloadedRoot == true) {
            rootSeen = true
            return if (stable(current!!, now)) Decision.PUBLISH else Decision.WAIT
        }
        if (rootSeen || pending == Action.DOWNLOADS) { candidate = null; return Decision.WAIT }
        if (pending == null) { candidate = null; return Decision.NAVIGATE }
        val progressed = downloadedEntry || current != null && current != origin
        if (!progressed) { candidate = null; return Decision.WAIT }
        if (!stable(current!!, now)) return Decision.WAIT
        pending = null; candidate = null
        return Decision.NAVIGATE
    }
}
