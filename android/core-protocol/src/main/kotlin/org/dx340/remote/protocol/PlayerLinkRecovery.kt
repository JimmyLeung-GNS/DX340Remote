package org.dx340.remote.protocol

/** Retries only a previously authorized, still bonded player. No requests are stored here. */
class PlayerLinkRecovery {
    enum class Step { DIRECT, FIND_SAVED, FINAL, WAIT, LAST_DIRECT, VISIBLE_WAIT, STOP }
    var saved = false; private set
    var probingReplacement = false; private set
    private var canWait = false
    private var next = Step.STOP
    val setupTimeoutMs get() = if (saved) 8_000L else 30_000L

    fun begin(approvedBond: Boolean, resume: Boolean = false) {
        probingReplacement = false
        saved = approvedBond
        canWait = approvedBond && resume
        next = if (saved) Step.FIND_SAVED else Step.STOP
    }

    /** A CCC write or service discovery alone must not reset the budget. */
    fun authorized() {
        probingReplacement = false
        saved = true
        canWait = true
        next = Step.DIRECT
    }

    /** One final availability request is only for a missing peripheral while
     * the approved Remote is in use. Never extend discovery or a handshake. */
    fun afterLoss(stillBonded: Boolean, visible: Boolean = false, unavailable: Boolean = false,
                  serviceRemoved: Boolean = false): Step {
        if (!saved || !stillBonded) next = Step.STOP
        // A player powering down can remove its service just before losing
        // the link. An immediate connect can reclaim a stale ATT channel.
        // Spend the existing exact-player scan first, without adding retries.
        probingReplacement = serviceRemoved && next == Step.DIRECT
        if (probingReplacement) next = Step.FIND_SAVED
        val step = if (next == Step.VISIBLE_WAIT && (!visible || !unavailable)) Step.STOP else next
        next = when (step) {
            Step.DIRECT -> Step.FIND_SAVED
            Step.FIND_SAVED -> Step.FINAL
            Step.FINAL -> if (canWait) Step.WAIT else Step.STOP
            Step.WAIT -> Step.LAST_DIRECT
            Step.LAST_DIRECT -> Step.VISIBLE_WAIT
            Step.VISIBLE_WAIT, Step.STOP -> Step.STOP
        }
        return step
    }

    companion object {
        const val WAIT_MS = 60_000L
        const val VISIBLE_WAIT_MS = 180_000L
        // Waiting owns a live autoConnect request and its original deadline.
        // Returning to the activity must not cancel it or replenish retries.
        fun canResume(wanted: Boolean, phase: String, approvedId: String?, bondedId: String?) =
            wanted && (phase == "idle" || phase == "failed") && !approvedId.isNullOrBlank() && approvedId == bondedId
    }
}
