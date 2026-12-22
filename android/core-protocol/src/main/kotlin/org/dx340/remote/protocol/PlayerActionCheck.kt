package org.dx340.remote.protocol

/**
 * Track only the live request ids and delivery evidence, never their payloads.
 * A missing reply cannot tell us whether the player performed the action.
 */
class PlayerActionCheck {
    enum class Next { NONE, READ, RECONNECT }

    private val delivery = mutableMapOf<String, Boolean>()
    private var volumeId: String? = null
    var waitingForLevel = false
        private set

    fun begin(id: String, operation: String) {
        if (id.isEmpty() || id in delivery) return
        if (operation !in mutations && operation != "BROWSE" && operation != "GET_QUEUE") return
        delivery[id] = false
        if (operation == "ADJUST_VOLUME") {
            volumeId = id
            waitingForLevel = true
        }
    }

    /** A complete ATT write or a matched ACCEPTED proves delivery, not success. */
    fun delivered(id: String) {
        if (id in delivery) delivery[id] = true
    }

    fun finish(id: String) {
        delivery.remove(id)
        if (volumeId == id) volumeId = null
    }

    fun requireLevel() { waitingForLevel = true }

    /** A state received while volume is pending may predate the actual change. */
    fun observedState() {
        if (volumeId == null) waitingForLevel = false
    }

    fun expired(id: String, approvedLink: Boolean, readPending: Boolean): Next {
        val delivered = delivery[id] ?: return Next.NONE
        finish(id)
        return when {
            !approvedLink -> Next.NONE
            !delivered -> Next.RECONNECT
            readPending -> Next.NONE
            else -> Next.READ
        }
    }

    fun clear() {
        delivery.clear()
        volumeId = null
        waitingForLevel = false
    }

    companion object {
        val mutations = setOf("SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK", "SELECT_SOURCE",
            "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME")
    }
}
