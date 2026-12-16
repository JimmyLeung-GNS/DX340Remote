package org.dx340.remote.host

import org.dx340.remote.sources.AppleLyrics
import org.dx340.remote.sources.AppleLyrics.Display
import org.dx340.remote.sources.AppleLyrics.Panel

/** One explicit read, bounded by elapsed time. Each button can be pressed at
 * most once, even if the app takes several frames to redraw. */
internal class AppleLyricsReader(
    private val clock: () -> Long,
    private val later: (Long, () -> Unit) -> Unit,
    private val current: () -> Boolean,
    private val read: () -> View,
    private val launch: () -> Unit,
    private val act: (View, String) -> Unit,
    private val dismiss: (View) -> Boolean,
    private val complete: (Display?, String?) -> Unit
) {
    data class View(val window: Int, val panel: Panel?, val display: Display?)
    private var ended = false
    private var launched = false
    private var opened = false
    private var pressed = false
    private var expanded = false
    private var window: Int? = null
    private var last: Display? = null
    private var deadline = 0L
    private var expandedSince: Long? = null

    fun start() {
        deadline = clock() + 6600
        check()
    }

    fun cancel(reason: String) = finish(null, reason)
    private fun finish(value: Display?, error: String?) {
        if (ended) return
        ended = true
        last = null
        if (!current()) complete(null, "EXPIRED_ITEM") else complete(value, error)
    }

    private fun result(view: View, error: String?) {
        if (ended || !current()) return cancel("EXPIRED_ITEM")
        val value = if (error == null) view.display else null
        if (opened && expanded && window == view.window && view.panel?.mini == null &&
            view.panel?.expanded == true && runCatching { dismiss(view) }.getOrDefault(false)) {
            // Give Apple time to expose its original list before a fresh tap.
            later(450) { finish(value, error) }
        } else finish(value, error)
    }

    private fun check() {
        if (ended) return
        if (!current()) return cancel("EXPIRED_ITEM")
        val view = try { read() } catch (e: Exception) {
            last = null
            val issue = e.message
            if (clock() < deadline && issue in setOf("UI_TREE_CHANGED", "UI_FOREGROUND_REQUIRED")) {
                if (issue == "UI_FOREGROUND_REQUIRED" && window == null && !launched) {
                    launched = true
                    if (!current() || runCatching { launch() }.isFailure) return cancel("UI_FOREGROUND_REQUIRED")
                }
                return later(220, ::check)
            }
            return cancel(if (issue == "UI_SCREEN_UNLOCK_REQUIRED") issue else "UI_FOREGROUND_REQUIRED")
        }
        if (window == null) window = view.window
        if (window != view.window || !current()) return cancel("EXPIRED_ITEM")
        val panel = view.panel
        if (panel == null || panel.mini != null) last = null
        if (clock() >= deadline) {
            if (panel == null) return cancel("LYRICS_UNAVAILABLE")
            return result(view, "LYRICS_UNAVAILABLE")
        }
        if (panel == null) return later(250, ::check)
        val mini = panel.mini
        if (mini != null) {
            if (expanded) return cancel("UI_ACTION_INTERRUPTED")
            if (!opened) {
                if (runCatching { act(view, mini) }.isFailure) return cancel("UI_ACTION_FAILED")
                opened = true
            }
            return later(320, ::check)
        }
        expanded = true
        if (expandedSince == null) expandedSince = clock()
        if (view.display != null) {
            if (last == view.display) return result(view, null)
            last = view.display
        } else {
            last = null
            val button = panel.lyrics
            if ((button == null || pressed && !panel.selected) && clock() - (expandedSince ?: clock()) > 2100) {
                return result(view, "LYRICS_UNAVAILABLE")
            }
            if (button != null && !panel.selected && !pressed) {
                pressed = true
                if (runCatching { act(view, button) }.isFailure) return result(view, "LYRICS_UNAVAILABLE")
                return later(480, ::check)
            }
        }
        later(260, ::check)
    }
}
