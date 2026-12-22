package org.dx340.remote.protocol

import java.util.UUID

/** Legacy ids stay recorded for the epoch. Ordered requests may discard completed
 * bodies because the cursor still rejects every older id for this lease. */
class CommandLedger private constructor(private val limit: Int, val series: String?) {
    constructor(limit: Int = 2048) : this(limit, null)

    companion object {
        internal fun ordered() = CommandLedger(32, RequestSequence.PREFIX + UUID.randomUUID().toString().replace("-", ""))
    }

    var cursor = 0
        private set
    internal val size get() = entries.size
    private val entries = linkedMapOf<String, Pair<String, String?>>()
    @Synchronized fun begin(id: String, fingerprint: String): String? {
        require(id.matches(Regex("[A-Za-z0-9-]{1,64}"))) { "MALFORMED_MESSAGE" }
        val number = if (series != null) {
            require(id.startsWith("$series-")) { "STALE_REQUEST_SERIES" }
            val digits = id.substring(series.length + 1)
            digits.toIntOrNull()?.takeIf { it > 0 && it.toString() == digits } ?: error("MALFORMED_MESSAGE")
        } else {
            // An expired ordered id must never become a new legacy command.
            require(!id.startsWith(RequestSequence.PREFIX)) { "STALE_REQUEST_SERIES" }
            null
        }
        entries[id]?.let {
            require(it.first == fingerprint) { "REQUEST_ID_REUSED" }
            return it.second ?: "PENDING"
        }
        if (number == null) check(entries.size < limit) { "SESSION_LIMIT" }
        else {
            require(number > cursor) { "REQUEST_EXPIRED" }
            cursor = number
            if (entries.size >= limit) {
                val oldest = entries.entries.firstOrNull { it.value.second != null } ?: error("SOURCE_BUSY")
                entries.remove(oldest.key)
            }
        }
        entries[id] = fingerprint to null
        return null
    }
    @Synchronized fun finish(id: String, result: String) {
        // A late adapter callback may follow a timeout, or even eviction.
        // Never revive a retired request or replace its first terminal reply.
        val entry = entries[id] ?: return
        if (entry.second == null) entries[id] = entry.first to result
    }
}

/** Optional v1 extension. Bootstrap and older players always use ordinary UUIDs. */
class RequestSequence {
    companion object { const val PREFIX = "dx1-" }
    private var series: String? = null
    private var cursor = 0

    fun install(value: String?, position: String?) {
        val base = position?.toIntOrNull()
        if (value == null || !value.matches(Regex("dx1-[0-9a-f]{32}")) ||
            base == null || base < 0 || base.toString() != position) {
            clear()
            return
        }
        cursor = if (series == value) maxOf(cursor, base) else base
        series = value
    }

    fun next(bootstrap: Boolean): String {
        val prefix = series
        if (bootstrap || prefix == null || cursor == Int.MAX_VALUE) return UUID.randomUUID().toString()
        cursor++
        return "$prefix-$cursor"
    }

    fun clear() { series = null; cursor = 0 }
}

object RoutingPolicy {
    fun validate(expectedHost: String, host: String, expectedSource: String, source: String, expectedEpoch: String, epoch: String, capability: Boolean) {
        require(host == expectedHost) { "STALE_HOST" }
        require(source == expectedSource) { "WRONG_SOURCE" }
        require(epoch == expectedEpoch) { "STALE_SOURCE" }
        require(capability) { "UNSUPPORTED_CAPABILITY" }
    }
}
