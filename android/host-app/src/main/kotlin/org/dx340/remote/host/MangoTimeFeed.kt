package org.dx340.remote.host

import org.dx340.remote.sources.MangoTime

/** One passive read per tick for idle links. No per-client polling or persistent samples. */
internal class MangoTimeFeed<L : Any>(
    private val target: () -> MangoTime?,
    private val read: (MangoTime) -> Long?,
    private val ready: (L) -> Boolean,
    private val now: () -> Long,
    private val send: (L, String, Long, Long) -> Unit,
    private val matches: (L, String) -> Boolean,
    private val schedule: (Long, () -> Unit) -> (() -> Unit)
) {
    private val readers = mutableMapOf<L, Pair<String, Long>?>()
    private var cancel: (() -> Unit)? = null
    private var displayOn = true
    val size get() = readers.size

    fun set(lease: L, visible: Boolean) {
        if (visible) {
            readers.putIfAbsent(lease, null)
            changed()
        } else {
            readers.remove(lease)
            if (readers.isEmpty()) {
                cancel?.invoke()
                cancel = null
            }
        }
    }

    fun changed() = arm(200)

    // A hidden display has no clock. Cancel its slower backoff on wake
    // instead of waiting up to 1.5 seconds for the first fresh observation.
    // The existing read still requires an unlocked, unobscured Mango window.
    fun displayChanged(visible: Boolean) {
        displayOn = visible
        cancel?.invoke()
        cancel = null
        if (!visible) readers.keys.toList().forEach { readers[it] = null }
        if (visible) changed()
    }

    /** A confirmed fragment released the transport. Only this reader may use
     * this slot. Do not start another timer, replay an old value or wake Mango. */
    fun lyricProgress(lease: L, authorized: (L) -> Boolean) {
        if (!displayOn || lease !in readers || !authorized(lease)) return
        val track = runCatching { target() }.getOrNull() ?: return
        if (!matches(lease, track.key)) return
        observe(track, listOf(lease), authorized)
    }

    private fun arm(ms: Long) {
        if (!displayOn || cancel != null || readers.isEmpty()) return
        cancel = schedule(ms) {
            cancel = null
            tick()
        }
    }

    private fun tick() {
        val track = runCatching { target() }.getOrNull()
        if (track == null) {
            // A pause or a different source. Wait for a source callback before reading again.
            readers.keys.toList().forEach { readers[it] = null }
            return
        }
        val links = readers.keys.toList().filter { matches(it, track.key) && ready(it) }
        if (links.isEmpty()) return arm(450)
        // Count window access against the 400 ms poll interval. Leave
        // the main thread time to process BLE callbacks after a slow read.
        val start = now()
        val visible = observe(track, links, ready)
        arm(if (visible) 400L - (now() - start).coerceIn(0L, 200L) else 1_500L)
    }

    private fun observe(track: MangoTime, links: List<L>, eligible: (L) -> Boolean): Boolean {
        val observedAt = now()
        val value = runCatching { read(track) }.getOrNull()
        if (value == null) {
            // Hidden or locked. Never try to open the screen. A future visible
            // reading, even of the same second, can establish freshness again.
            readers.keys.toList().forEach { readers[it] = null }
            return false
        }
        if (displayOn && value in 0..track.duration && value % 1000 == 0L && runCatching { target() }.getOrNull() == track) {
            val reading = track.key to value
            for (link in links) {
                if (link !in readers || readers[link] == reading || !matches(link, track.key) || !eligible(link)) continue
                readers[link] = reading
                send(link, track.key, value, observedAt)
            }
        }
        return true
    }
}
