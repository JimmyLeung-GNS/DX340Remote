package org.dx340.remote.host

import org.dx340.remote.sources.LyricClockSample

/**
 * A bounded, opt-in clock for one song on one authorized link. The phone already has the lines.
 * No polling when paused, no queued work behind a user action, and no continuation after reconnect.
 */
internal class LyricClock(
    private val now: () -> Long,
    private val sample: () -> LyricClockSample?,
    private val schedule: (Long, () -> Unit) -> (() -> Unit)
) {
    private class Session(val id: String, val key: String, val until: Long,
                          val valid: () -> Boolean, val send: (LyricClockSample) -> Unit)
    private var session: Session? = null
    private var cancel: (() -> Unit)? = null

    fun start(id: String, key: String, valid: () -> Boolean, send: (LyricClockSample) -> Unit): LyricClockSample {
        require(id.matches(Regex("[a-f0-9]{32}")) && key.matches(Regex("[a-f0-9]{64}"))) { "INVALID_ARGUMENT" }
        require(valid()) { "AUTHORIZATION_DENIED" }
        val current = sample()?.takeIf { it.key == key && it.progress.position < it.duration } ?: error("EXPIRED_ITEM")
        clear()
        val active = Session(id, key, now() + 3_600_000, valid, send)
        session = active
        arm(active, current)
        return current
    }

    fun stop(id: String) {
        if (session?.id == id) clear()
    }

    fun clear() {
        session = null
        cancel?.invoke()
        cancel = null
    }

    /** State changes already deliver full snapshots. Restart ticking only for the same song. */
    fun changed() {
        val active = session ?: return
        val current = current(active) ?: return
        if (!current.playing) {
            cancel?.invoke()
            cancel = null
        } else if (cancel == null) arm(active, current)
    }

    private fun current(active: Session): LyricClockSample? {
        if (session !== active) return null
        val value = runCatching {
            if (now() < active.until && active.valid()) sample()?.takeIf {
                it.key == active.key && it.progress.position < it.duration
            } else null
        }.getOrNull()
        if (value == null) clear()
        return value
    }

    private fun arm(active: Session, value: LyricClockSample) {
        if (!value.playing || value.progress.position >= value.duration) return
        // At most one small indication sequence each three seconds. A busy link skips the tick.
        cancel = schedule(3000) {
            val fresh = current(active) ?: return@schedule
            cancel = null
            if (fresh.playing && fresh.progress.position < fresh.duration) {
                if (runCatching { active.send(fresh) }.isFailure) clear()
                else if (session === active) arm(active, fresh)
            }
        }
    }
}
