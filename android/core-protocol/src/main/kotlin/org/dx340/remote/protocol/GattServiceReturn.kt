package org.dx340.remote.protocol

/**
 * Companion may remove its service briefly when its process is replaced.
 * Only a previously authorized live link can wait here. Missing records
 * never count as a successful discovery, and no command is stored.
 */
class GattServiceReturn(
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> Unit
) {
    private var started: Long? = null
    private var attempts = 0
    private var ticket = 0L

    /** Only the gap from an approved Service Changed to a usable discovery. */
    val awaitingReplacement get() = started != null

    /** A scan can still find the outgoing radio while the player is restarting.
     * Only the first new client gets this probe. Discovery completion, a fresh
     * Service Changed or cancellation retires it without changing setup time. */
    fun watchReplacement(expired: () -> Unit) {
        val pending = ++ticket
        schedule(LIMIT_MS) {
            if (ticket != pending) return@schedule
            ticket++
            expired()
        }
    }

    /** A fresh Service Changed supersedes a pending timer, even during setup. */
    fun changed(wasAuthorized: Boolean) {
        ticket++
        if (wasAuthorized && started == null) started = now()
    }

    /** Call only for a successful discovery with the entire player service absent. */
    fun missing(check: () -> Boolean, discover: () -> Unit, failed: () -> Unit): Boolean {
        val start = started ?: return false
        val delay = when (attempts) {
            0 -> 650L
            1 -> 1_300L
            else -> return false
        }
        val elapsed = now() - start
        if (elapsed !in 0..(LIMIT_MS - delay) || !check()) return false
        attempts++
        val pending = ++ticket
        schedule(delay) {
            if (ticket != pending) return@schedule
            ticket++
            if (now() - start !in 0..LIMIT_MS || !check()) failed()
            else discover()
        }
        return true
    }

    fun clear() {
        ticket++
        attempts = 0
        started = null
    }

    private companion object { const val LIMIT_MS = 3_000L }
}
