package org.dx340.remote.controller

/** Lock-screen text is selected from fixed phases, never titles, device IDs or errors. */
internal object RemoteNotice {
    fun message(phase: String) = when (phase) {
        "connected" -> "Connected to your player"
        "searching" -> "Looking for your player"
        "waiting" -> "Waiting for your player"
        "retrying" -> "Reconnecting to your player"
        "approval" -> "Approve this phone on your player"
        "busy" -> "Open Remote to switch control"
        "switching" -> "Switching control to this phone"
        else -> "Connecting to your player"
    }
}
