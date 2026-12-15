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
        try {
            schedule(delay) {
                if (finished) return@schedule
                val frame = runCatching {
                    if (!allowed() || now() !in earliest..(start + 2_500)) return@runCatching null
                    val current = read()
                    current.takeIf { matches(it, window, original) && allowed() && now() in earliest..(start + 2_500) }
                }.getOrNull()
                if (frame == null || second) finish(frame) else later(450, true)
            }
        } catch (_: Exception) { cancel() }
    }
}
