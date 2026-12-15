package org.dx340.remote.protocol

/** Retries only a previously authorized, still bonded player. No requests are stored here. */
class PlayerLinkRecovery {
    enum class Step { DIRECT, FIND_SAVED, FINAL, WAIT, STOP }
    var saved = false; private set
    private var canWait = false
    private var next = Step.STOP
    val setupTimeoutMs get() = if (saved) 8_000L else 30_000L

    fun begin(approvedBond: Boolean) {
        saved = approvedBond
        canWait = false
        next = if (saved) Step.FIND_SAVED else Step.STOP
    }

    /** A CCC write or service discovery alone must not reset the budget. */
    fun authorized() {
        saved = true
        canWait = true
        next = Step.DIRECT
    }

    fun afterLoss(stillBonded: Boolean): Step {
        if (!saved || !stillBonded) next = Step.STOP
        val step = next
        next = when (step) {
            Step.DIRECT -> Step.FIND_SAVED
            Step.FIND_SAVED -> Step.FINAL
            Step.FINAL -> if (canWait) Step.WAIT else Step.STOP
            Step.WAIT, Step.STOP -> Step.STOP
        }
        return step
    }

    companion object {
        fun canResume(wanted: Boolean, phase: String, approvedId: String?, bondedId: String?) =
            wanted && phase in setOf("idle", "failed", "waiting") && !approvedId.isNullOrBlank() && approvedId == bondedId
    }
}
