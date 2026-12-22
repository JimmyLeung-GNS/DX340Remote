package org.dx340.remote.sources

/**
 * The list of connected devices can stay constant while Android changes its
 * preferred media route. Only keep local port ids/types. No names, addresses
 * or route identifiers go into diagnostic output or Bluetooth messages.
 */
internal class MediaRouteObservation(private val supportsRouteQuery: Boolean = true) {
    data class Port(val id: Int, val type: Int)
    data class Reading(val changed: Boolean, val singleType: Int?, val available: Boolean)
    private var last: Set<Port>? = null

    fun observe(ports: Collection<Port>?): Reading {
        val next = ports?.toSet()?.takeIf { it.isNotEmpty() }
        val previous = last
        if (next == null) {
            // Preserve the previous reading and any local limits. A temporary
            // query failure cannot turn a limited output into a new one.
            // Only Android versions without the public API can use the
            // connected inventory alone. This includes the first read and
            // the period just after Android has added or removed a device.
            return Reading(false, null, !supportsRouteQuery && previous == null)
        }
        last = next
        return Reading(previous != null && previous != next, next.singleOrNull()?.type, true)
    }

    fun reset() { last = null }
}
