package org.dx340.remote.host

import org.dx340.remote.sources.MangoTime

/** A single passive read for all interested, idle links. No per-client polling or persistent samples. */
internal class MangoTimeFeed<L : Any>(
    private val target: () -> MangoTime?,
    private val read: (MangoTime) -> Long?,
    private val ready: (L) -> Boolean,
    private val send: (L, String, Long) -> Unit,
    private val schedule: (Long, () -> Unit) -> (() -> Unit)
) {
    private val readers = mutableMapOf<L, Pair<String, Long>?>()
    private var cancel: (() -> Unit)? = null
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

    private fun arm(ms: Long) {
        if (cancel != null || readers.isEmpty()) return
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
        val links = readers.keys.toList().filter { ready(it) }
        if (links.isEmpty()) return arm(450)
        val value = runCatching { read(track) }.getOrNull()
        if (value == null) {
            // Hidden or locked. Never try to open the screen. A future visible
            // reading, even of the same second, can establish freshness again.
            readers.keys.toList().forEach { readers[it] = null }
            return arm(1_500)
        }
        if (value in 0..track.duration && value % 1000 == 0L && runCatching { target() }.getOrNull() == track) {
            val reading = track.key to value
            for (link in links) {
                if (link !in readers || readers[link] == reading || !ready(link)) continue
                readers[link] = reading
                send(link, track.key, value)
            }
        }
        arm(400)
    }
}
