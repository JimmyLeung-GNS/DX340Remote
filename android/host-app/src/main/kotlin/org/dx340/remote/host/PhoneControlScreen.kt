package org.dx340.remote.host

/** A single action for the current radio, enrollment and ownership state. */
internal data class PhoneControlScreen(val title: String, val hint: String, val action: String? = null,
                                      val request: String? = null) {
    companion object {
        fun resolve(permission: Boolean, bluetooth: Boolean, approved: Boolean, running: Boolean,
                    restoring: Boolean, failed: Boolean, advertising: Boolean, connected: Boolean,
                    pending: Boolean, joining: Boolean, seconds: Long, retrying: Boolean = false): PhoneControlScreen {
            val start = if (approved) "START" else "PAIR"
            return when {
                !permission -> PhoneControlScreen("Allow nearby devices", "Companion uses Bluetooth to connect to your phone.", "Allow Bluetooth", start)
                !bluetooth -> PhoneControlScreen("Bluetooth is off",
                    if (running) "Phone control will resume when Bluetooth is on." else "Use Bluetooth to control music from your phone.",
                    "Turn on Bluetooth", if (running) "RADIO" else start)
                retrying -> PhoneControlScreen("Restoring phone control", "Keep Bluetooth on. Companion will try again automatically. You can turn off the display.")
                restoring -> PhoneControlScreen("Starting phone control…", "Keep your phone nearby.")
                !running -> PhoneControlScreen("Phone control is off", "Music plays on this player. Your phone is the remote.",
                    if (approved) "Enable phone control" else "Set up first phone", start)
                failed -> PhoneControlScreen("Bluetooth needs a restart", "Restart phone control, then reconnect from your phone.", "Restart phone control", start)
                !advertising -> PhoneControlScreen("Starting phone control…", "Waiting for Bluetooth to start.")
                connected -> PhoneControlScreen("Phone connected", "You can close this screen and turn off the display. If the player stops Companion, reopen it once.")
                pending && seconds > 0 -> PhoneControlScreen("Approve your phone", "Check the device below. Setup closes in ${seconds}s.")
                pending -> PhoneControlScreen("Setup expired", "Reopen setup to review the request below.", "Reopen phone setup", "PAIR")
                seconds > 0 -> PhoneControlScreen("Ready to pair · ${seconds}s", "Tap Connect on your phone, confirm matching Bluetooth codes, then approve the phone here.")
                joining -> PhoneControlScreen("Connecting…", "Waiting for your phone to finish connecting.")
                !approved -> PhoneControlScreen("Add your first phone", "Open setup here, then tap Connect in the phone app.", "Set up first phone", "PAIR")
                else -> PhoneControlScreen("Ready to connect", "Open Remote on an approved phone. You can turn off this display.", "Set up a new phone", "PAIR")
            }
        }
    }
}

/** Keep the service listening for Bluetooth even when Companion opens with the radio off. */
internal object VisibleControl {
    fun request(enabled: Boolean, permission: Boolean, bluetooth: Boolean, running: Boolean,
                starting: Boolean, failed: Boolean, pending: String?): String? {
        if (starting || !permission) return null
        if (bluetooth && pending in setOf("START", "PAIR", "PROBE")) return pending
        return if (enabled && !running && !failed) "RESUME" else null
    }
}
