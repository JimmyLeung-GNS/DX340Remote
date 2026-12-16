package org.dx340.remote.host

/** Only an explicit, authorized SELECT_SOURCE sets this player-wide preference.
 * Probes and local verification screens can change the live registry without
 * overwriting it. Starting a new service never repeats a controller request. */
internal class PhoneMusicSource(
    private val packages: List<String>,
    private val installed: (String) -> Boolean,
    private val read: () -> String?,
    private val write: (String) -> Unit
) {
    private fun available(pkg: String) = pkg in packages && try {
        installed(pkg)
    } catch (_: Exception) { false }

    fun initial(): String {
        val saved = try { read() } catch (_: Exception) { null }
        if (saved != null && available(saved)) return saved
        // If all apps are unavailable the existing first source still has a
        // defined identity, with its unavailable capabilities visible.
        return packages.firstOrNull { it != saved && available(it) } ?: packages.first()
    }

    fun choose(pkg: String, select: (String) -> Unit) {
        require(available(pkg)) { "MISSING_SOURCE" }
        select(pkg)
        // A storage failure must not turn an applied choice into a failed
        // command and encourage the user to repeat it.
        try { write(pkg) } catch (_: Exception) { }
    }
}
