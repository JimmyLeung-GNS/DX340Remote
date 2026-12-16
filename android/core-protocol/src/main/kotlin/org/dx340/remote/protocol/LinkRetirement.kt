package org.dx340.remote.protocol

/** Main-thread transport cleanup. Release an old client before starting its replacement. */
class LinkRetirement<T : Any>(private val schedule: (Long, () -> Unit) -> (() -> Unit)) {
    companion object {
        const val TIMEOUT_MS = 2_000L
        // Android can hold an idle ATT channel briefly after the last client
        // closes. An immediate reconnect after a missing write callback may
        // reclaim the same stalled channel. Ordinary returns have no delay.
        // The tested Pixel usually released the unclaimed link after ~4.1s.
        // This is a bounded grace period, not a platform disconnect guarantee.
        const val WRITE_TIMEOUT_QUIET_MS = 5_250L
    }
    private class Entry<T>(val token: T, val close: (String) -> Unit, val writeTimedOut: Boolean) { var cancel: (() -> Unit)? = null }
    private var retiring: Entry<T>? = null
    private var waiting: (() -> Unit)? = null
    private var quiet: Any? = null

    fun contains(token: T) = retiring?.token === token
    fun whenIdle(action: () -> Unit) {
        waiting = action
        drain()
    }
    fun cancelWaiting() { waiting = null }
    fun retire(token: T, disconnect: () -> Unit, close: (String) -> Unit, writeTimedOut: Boolean = false) {
        check(retiring == null && quiet == null) { "Previous link must retire before replacement" }
        val entry = Entry(token, close, writeTimedOut); retiring = entry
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
    private fun finish(entry: Entry<T>, reason: String) {
        if (retiring !== entry) return
        // Invalidate first: cancellation or a late callback cannot retire a replacement.
        retiring = null
        entry.cancel?.invoke(); entry.cancel = null
        if (!entry.writeTimedOut) {
            try { entry.close(reason) } finally { drain() }
            return
        }
        // Close now. Delay only the replacement, measuring from the actual
        // close even if disconnect() needed its entire callback deadline.
        val ticket = Any()
        quiet = ticket
        try { entry.close(reason) } finally {
            schedule(WRITE_TIMEOUT_QUIET_MS) {
                if (quiet === ticket) {
                    quiet = null
                    drain()
                }
            }
        }
    }
    private fun drain() {
        if (retiring != null || quiet != null) return
        val action = waiting; waiting = null
        action?.invoke()
    }
}
