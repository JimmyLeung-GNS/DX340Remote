package org.dx340.remote.host

import org.dx340.remote.sources.UiForegroundStartup

/**
 * Restore only the original window of an issued Apple page. This runs before
 * live row validation and has no way to dispatch, rewind or replay a selection.
 */
internal class ApplePageReturn(
    private val now: () -> Long,
    private val later: (Long, () -> Unit) -> Unit,
    private val issue: () -> String?,
    private val window: () -> Window,
    private val mayLaunch: () -> Boolean,
    private val launch: () -> Unit,
    private val done: (String?) -> Unit,
    private val settlePlaylist: Boolean = false
) {
    enum class Window { READY, MISSING, CHANGED, OBSCURED, TRANSITION }
    private var ended = false
    private val startup = UiForegroundStartup()
    private var deadline = 0L
    private var seen = false
    private var confirming = false
    private var launched = false

    fun start() {
        deadline = now() + 2000
        check()
    }
    fun cancel(reason: String) = finish(reason)
    private fun finish(error: String?) {
        if (ended) return
        ended = true
        done(error)
    }
    private fun check() {
        if (ended) return
        val error = try {
            checkWindow()
        } catch (_: Exception) { "UI_FOREGROUND_REQUIRED" }
        if (error != null) finish(error)
        else if (seen) finish(null)
        else later(if (confirming) 250 else 125, ::check)
    }
    private fun checkWindow(): String? {
        issue()?.let { return it }
        if (launched && !mayLaunch()) return "UI_ACTION_INTERRUPTED"
        if (now() >= deadline) return "UI_FOREGROUND_REQUIRED"
        val current = window()
        // On wake the 7.1 playlist can be focused before Android publishes
        // its scroll actions. Let it finish drawing within the same budget.
        // Once seen, losing this window must never launch or switch apps.
        if (confirming && current != Window.READY) return "STALE_LIBRARY"
        when (current) {
            Window.READY -> {
                if (settlePlaylist && !confirming) {
                    confirming = true
                    return issue()
                }
                seen = true
                return issue()
            }
            Window.CHANGED -> return "STALE_LIBRARY"
            // The short-lived wake activity can be leaving while the launcher
            // comes into focus. Neither window proves that Apple was visible.
            Window.TRANSITION -> Unit
            Window.OBSCURED -> startup.observed() // Never launch over this window.
            Window.MISSING -> when (startup.missing(now())) {
                UiForegroundStartup.Missing.FAIL -> return "UI_ACTION_INTERRUPTED"
                UiForegroundStartup.Missing.LAUNCH -> {
                    if (!mayLaunch()) return "UI_FOREGROUND_REQUIRED"
                    issue()?.let { return it }
                    launched = true
                    launch()
                }
                UiForegroundStartup.Missing.WAIT -> Unit
            }
        }
        return null
    }
}
