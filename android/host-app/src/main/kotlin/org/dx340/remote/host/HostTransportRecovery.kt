package org.dx340.remote.host

/** Bounded transport recreation, never command retries or controller approval. */
internal class HostTransportRecovery {
    companion object { const val WINDOW_MS = 60_000L }
    private val attempts = ArrayDeque<Long>()
    private var lastClock: Long? = null
    fun availableIn(now: Long, enabled: Boolean, permissions: Boolean, radioOn: Boolean): Long? {
        if (!enabled || !permissions || !radioOn || now < 0 || lastClock?.let { now < it } == true) return null
        lastClock = now
        while (attempts.firstOrNull()?.let { now - it >= WINDOW_MS } == true) attempts.removeFirst()
        return if (attempts.size < 2) 0L else WINDOW_MS - (now - attempts.first())
    }

    fun request(now: Long, enabled: Boolean, permissions: Boolean, radioOn: Boolean): Boolean {
        if (availableIn(now, enabled, permissions, radioOn) != 0L) return false
        attempts.addLast(now)
        return true
    }
    fun explicitRestart() { attempts.clear(); lastClock = null }
}

/**
 * Reserve no slot while waiting. Count actual starts, including a delayed last try.
 * A quiet minute separates bursts. Only an explicit local restart clears the budget.
 */
internal class HostTransportBackoff {
    private val limit = HostTransportRecovery()
    private var lastStart: Long? = null
    private var consecutive = 0

    // A visible return can admit one more attempt. It can neither clear the
    // rolling limit nor create a new automatic burst on every activity resume.
    fun delayMs(now: Long, enabled: Boolean, permissions: Boolean, radioOn: Boolean,
                reopened: Boolean = false): Long? {
        val remaining = limit.availableIn(now, enabled, permissions, radioOn) ?: return null
        if (lastStart?.let { now - it >= HostTransportRecovery.WINDOW_MS } == true) consecutive = 0
        if (reopened && consecutive >= 3) consecutive = 2
        return if (consecutive < 3) maxOf(500L, remaining) else null
    }

    fun request(now: Long, enabled: Boolean, permissions: Boolean, radioOn: Boolean): Boolean {
        // A late callback alone must never renew the burst.
        if (consecutive >= 3 || !limit.request(now, enabled, permissions, radioOn)) return false
        lastStart = now
        consecutive++
        return true
    }

    fun explicitRestart() {
        limit.explicitRestart()
        lastStart = null
        consecutive = 0
    }
}
