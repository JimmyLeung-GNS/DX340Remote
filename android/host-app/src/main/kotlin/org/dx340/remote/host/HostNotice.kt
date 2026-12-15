package org.dx340.remote.host

/** Fixed, non-identifying connection states for the ongoing player notification. */
internal object HostNotice {
    const val STARTING = "Starting phone control"
    const val OFF = "Waiting for Bluetooth to turn on"

    fun message(bluetooth: Boolean, recovering: Boolean, restart: Boolean,
                advertising: Boolean, connected: Boolean, pending: Boolean) = when {
        !bluetooth -> OFF
        recovering -> "Restoring phone control"
        restart -> "Open Companion to restart phone control"
        !advertising -> STARTING
        connected -> "Phone connected"
        pending -> "Open Companion to review a phone request"
        else -> "Ready for phone control"
    }
}
