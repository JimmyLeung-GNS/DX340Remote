package org.dx340.remote.protocol

/** A client recovery bound, independent of the host's pairing/authorization windows. */
class ConnectionSetupDeadline {
    companion object {
        const val TIMEOUT_MS = 60000L
        const val MESSAGE = "Connection timed out. Tap Connect to try again."

        /** Preserve the reason before clearing an unfinished approval or handoff. */
        fun interrupted(phase: String): String? = when (phase) {
            "busy" -> "The offer to switch control ended. Tap Connect to check who has control."
            "switching" -> "The player didn’t confirm the switch. Tap Connect to check who has control."
            "approval" -> "Phone approval didn’t finish. Open phone setup in Companion, then tap Connect."
            else -> null
        }
    }
    private var generation = 0L
    private var startedAt: Long? = null
    val active get() = startedAt != null
    fun begin(nowMs: Long): Long {
        require(nowMs >= 0)
        generation++; startedAt = nowMs
        return generation
    }
    fun clear() { generation++; startedAt = null }
    fun expired(nowMs: Long, ticket: Long? = null): Boolean {
        val start = startedAt ?: return false
        if (ticket != null && ticket != generation) return false
        // Compare elapsed time rather than adding a deadline near Long.MAX_VALUE.
        return nowMs < start || nowMs - start >= TIMEOUT_MS
    }
}
