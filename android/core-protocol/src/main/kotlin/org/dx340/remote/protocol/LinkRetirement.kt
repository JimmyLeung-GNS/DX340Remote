package org.dx340.remote.protocol

/** Main-thread transport cleanup. Release an old client before starting its replacement. */
class LinkRetirement<T : Any>(private val schedule: (Long, () -> Unit) -> (() -> Unit)) {
    companion object {
        const val TIMEOUT_MS = 2_000L
        // Android can hold an idle ATT channel briefly after the last client
        // closes. An immediate reconnect after a missing write callback may
        // reclaim the same stalled channel. Ordinary returns have no delay.
        // The tested Pixel usually released the unclaimed link after ~4.1s.
        // Use a bounded fallback if no matching link-down event is available.
        const val WRITE_TIMEOUT_QUIET_MS = 7_500L
        const val DISCOVERY_TIMEOUT_QUIET_MS = 4_500L
    }
    enum class Pause(val maxMs: Long) {
        NONE(0L), WRITE(WRITE_TIMEOUT_QUIET_MS), DISCOVERY(DISCOVERY_TIMEOUT_QUIET_MS)
    }
    private class Entry<T>(val token: T, val close: (String) -> Unit, val pause: Pause) { var cancel: (() -> Unit)? = null }
    private var retiring: Entry<T>? = null
    private var waiting: (() -> Unit)? = null
    private var quiet: Entry<T>? = null

    val pause: Pause get() = (quiet ?: retiring)?.pause ?: Pause.NONE
    val awaitingRelease: Boolean get() = pause != Pause.NONE

    fun contains(token: T) = retiring?.token === token
    fun whenIdle(action: () -> Unit) {
        waiting = action
        drain()
    }
    fun cancelWaiting() { waiting = null }
    fun retire(token: T, disconnect: () -> Unit, close: (String) -> Unit, pause: Pause = Pause.NONE) {
        check(retiring == null && quiet == null) { "Previous link must retire before replacement" }
        val entry = Entry(token, close, pause); retiring = entry
        val cancel = schedule(TIMEOUT_MS) { finish(entry, "deadline") }
        if (retiring === entry) entry.cancel = cancel else cancel()
        if (retiring === entry) {
            try { disconnect() } catch (_: Exception) { finish(entry, "disconnect_failed") }
        }
    }
    fun disconnected(token: T): Boolean {
        val entry = retiring?.takeIf { it.token === token } ?: return false
        finish(entry, "disconnected")
        return true
    }
    /** A matching physical link-down event can end a post-timeout wait early.
     * It cannot close a client, queue an attempt or grant authorization. */
    fun linkReleased(matches: (T) -> Boolean): Boolean {
        val entry = quiet ?: return false
        if (!matches(entry.token)) return false
        resumeAfterClose(entry)
        return true
    }

    private fun resumeAfterClose(entry: Entry<T>) {
        if (quiet !== entry) return
        quiet = null
        entry.cancel?.invoke()
        entry.cancel = null
        drain()
    }
    private fun finish(entry: Entry<T>, reason: String) {
        if (retiring !== entry) return
        // Invalidate first: cancellation or a late callback cannot retire a replacement.
        retiring = null
        entry.cancel?.invoke(); entry.cancel = null
        if (entry.pause == Pause.NONE) {
            try { entry.close(reason) } finally { drain() }
            return
        }
        // Close now. Delay only the replacement, measuring from the actual
        // close even if disconnect() needed its entire callback deadline.
        quiet = entry
        try { entry.close(reason) } finally {
            val cancel = schedule(entry.pause.maxMs) { resumeAfterClose(entry) }
            if (quiet === entry) entry.cancel = cancel else cancel()
        }
    }
    private fun drain() {
        if (retiring != null || quiet != null) return
        val action = waiting; waiting = null
        action?.invoke()
    }
}
