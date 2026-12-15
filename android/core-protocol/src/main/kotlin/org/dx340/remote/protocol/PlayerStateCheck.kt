package org.dx340.remote.protocol

/**
 * A read already sent on foreground entry or Refresh doubles as a liveness
 * check. This never polls and never owns or reissues an operation.
 */
class PlayerStateCheck {
    enum class Outcome { NO_CHANGE, FRESH_STATE, INCONCLUSIVE, RECOVER }

    private var id: String? = null
    private var acknowledged = false
    private var heard = false
    private var fresh = false
    val waiting get() = id != null

    fun begin(request: String) {
        if (request.isEmpty() || waiting) return
        id = request
    }

    fun acknowledged(request: String) {
        if (request == id) acknowledged = true
    }

    /** Only receive traffic that already passed the current-host reply gate. */
    fun heardFromPlayer(stateUpdated: Boolean) {
        if (!waiting) return
        heard = true
        fresh = fresh || stateUpdated
    }

    fun clear(request: String? = null) {
        if (request != null && request != id) return
        id = null
        acknowledged = false
        heard = false
        fresh = false
    }

    /** Called after removing only this request from the pending set. */
    fun expired(request: String, approvedLink: Boolean, otherPending: Boolean): Outcome {
        if (request != id) return Outcome.NO_CHANGE
        val outcome = when {
            !approvedLink -> Outcome.NO_CHANGE
            fresh -> Outcome.FRESH_STATE
            !acknowledged || heard || otherPending -> Outcome.INCONCLUSIVE
            else -> Outcome.RECOVER
        }
        clear()
        return outcome
    }
}
