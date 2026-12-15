package org.dx340.remote.host

/** A single action for the current radio, enrollment and ownership state. */
internal data class PhoneControlScreen(val title: String, val hint: String, val action: String? = null,
                                      val request: String? = null) {
    companion object {
        fun resolve(permission: Boolean, bluetooth: Boolean, approved: Boolean, running: Boolean,
                    restoring: Boolean, failed: Boolean, advertising: Boolean, connected: Boolean,
                    pending: Boolean, joining: Boolean, seconds: Long): PhoneControlScreen {
            val start = if (approved) "START" else "PAIR"
            return when {
                !permission -> PhoneControlScreen("Allow nearby devices", "Companion uses Bluetooth to connect to your phone.", "Allow Bluetooth", start)
                !bluetooth -> PhoneControlScreen("Bluetooth is off", "Turn on Bluetooth to control music from your phone.", "Turn on Bluetooth", if (running) "RADIO" else start)
                restoring -> PhoneControlScreen("Starting phone control…", "Keep your phone nearby.")
                !running -> PhoneControlScreen("Phone control is off", "Music plays on this player. Your phone is the remote.",
                    if (approved) "Enable phone control" else "Set up first phone", start)
                failed -> PhoneControlScreen("Bluetooth needs a restart", "Restart phone control, then reconnect from your phone.", "Restart phone control", start)
                !advertising -> PhoneControlScreen("Starting phone control…", "Waiting for Bluetooth to start.")
                connected -> PhoneControlScreen("Phone connected", "You can turn the screen off. Disconnect in the phone’s Setup before adding a new phone.")
                pending && seconds > 0 -> PhoneControlScreen("Approve your phone", "Check the device below. Setup closes in ${seconds}s.")
                pending -> PhoneControlScreen("Setup expired", "Reopen setup to review the request below.", "Reopen phone setup", "PAIR")
                seconds > 0 -> PhoneControlScreen("Ready to pair · ${seconds}s", "Tap Connect on your phone, confirm matching Bluetooth codes, then approve the phone here.")
                joining -> PhoneControlScreen("Connecting…", "Waiting for your phone to finish connecting.")
                !approved -> PhoneControlScreen("Add your first phone", "Open setup here, then tap Connect in the phone app.", "Set up first phone", "PAIR")
                else -> PhoneControlScreen("Ready to connect", "Open Remote on an approved phone. Leave Companion running or reopen it if it stops.", "Set up a new phone", "PAIR")
            }
        }
    }
}
