package org.dx340.remote.host

import org.dx340.remote.sources.ParsedMangoUi

/**
 * The click has already been sent. Only an unchanged visible page can be
 * issued again with new controls. There is no navigation or playback here.
 */
internal class MangoPageRenewal<T>(
    private val window: Int,
    private val original: ParsedMangoUi,
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> Unit,
    private val allowed: () -> Boolean,
    private val read: () -> T,
    private val matches: (T, Int, ParsedMangoUi) -> Boolean,
    private val done: (T?) -> Unit
) {
    private var finished = false
    private val start = now()
    private var retriedSnapshot = false
    private var adjustedTimer = false

    fun start() = later(250, false)
    fun cancel() = finish(null)

    private fun finish(value: T?) {
        if (finished) return
        finished = true
        done(value)
    }

    private fun later(delay: Long, second: Boolean) {
        if (finished) return
        val earliest = now() + delay
        val deadline = start + 2_500
        if (earliest > deadline) return cancel()
        fun post(wait: Long) {
            try {
                schedule(wait) {
                    if (finished) return@schedule
                    try {
                        if (!allowed()) return@schedule cancel()
                        val time = now()
                        if (time !in start..deadline) return@schedule cancel()
                        if (time < earliest) {
                            // Handler uses uptime. Its millisecond boundary need
                            // not coincide with our elapsed-realtime clock.
                            if (adjustedTimer) return@schedule cancel()
                            adjustedTimer = true
                            return@schedule post(earliest - time + 1)
                        }
                        val frame = read()
                        if (finished || !matches(frame, window, original) ||
                            !allowed() || now() !in earliest..deadline) return@schedule cancel()
                        if (second) finish(frame) else later(450, true)
                    } catch (e: Exception) {
                        // An incomplete accessibility snapshot during a redraw
                        // is not a match. Start the two-read proof from scratch.
                        if (!retriedSnapshot && e.message == "UI_TREE_CHANGED") {
                            retriedSnapshot = true
                            later(180, false)
                        } else cancel()
                    }
                }
            } catch (_: Exception) { cancel() }
        }
        post(delay)
    }
}
