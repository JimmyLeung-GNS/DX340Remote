package org.dx340.remote.protocol

/** One GATT server generation. Only the advertiser callback proves discoverability. */
class PeripheralStartup(private val schedule: (Long, () -> Unit) -> (() -> Unit),
                        private val failed: (String, Boolean) -> Unit) {
    private enum class Phase { NEW, REGISTERING, ADVERTISING, READY, CLOSED }
    private var phase = Phase.NEW
    private var cancel: (() -> Unit)? = null
    val ready get() = phase == Phase.READY

    fun start() {
        check(phase == Phase.NEW)
        phase = Phase.REGISTERING
        cancel = schedule(10_000) {
            if (phase == Phase.REGISTERING || phase == Phase.ADVERTISING) fail("BLE_START_TIMEOUT:$phase")
        }
    }

    fun registered(): Boolean {
        if (phase != Phase.REGISTERING) return false
        phase = Phase.ADVERTISING
        return true
    }

    fun advertised(): Boolean {
        if (phase != Phase.ADVERTISING) return false
        phase = Phase.READY
        cancelDeadline()
        return true
    }

    fun fail(reason: String, retryable: Boolean = true) {
        if (phase != Phase.REGISTERING && phase != Phase.ADVERTISING) return
        close()
        failed(reason, retryable)
    }

    fun close() {
        phase = Phase.CLOSED
        cancelDeadline()
    }

    private fun cancelDeadline() {
        cancel?.invoke()
        cancel = null
    }
}
