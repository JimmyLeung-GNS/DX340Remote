package org.dx340.remote.sources

import org.json.JSONObject
import java.util.UUID

/** One observation shared across the recipients of a source change. */
class StateSample internal constructor(
    val state: JSONObject, private val position: Long?, private val updatedAt: Long?
) {
    internal data class Key(val fields: String, val position: Long?, val updatedAt: Long?)

    // Extrapolating progress isn't a new observation. A real seek, even while
    // paused, changes the source's sample. Without that sample compare everything.
    internal val key = Key(JSONObject().apply {
        for (name in state.keys()) {
            if (name != "position" || position == null) put(name, state.get(name))
        }
    }.toString(), position, updatedAt)

    // Phone-only browsing, cover and lyric availability may change as an
    // accessibility service reconnects. Never wake a Watch to refresh them.
    // Restrict both comparison and outgoing state to the same exact fields.
    internal val watch by lazy(LazyThreadSafetyMode.NONE) {
        val compact = JSONObject(state, WATCH_FIELDS)
        state.optJSONObject("capabilities")?.let { all ->
            val controls = JSONObject(all, WATCH_ACTIONS)
            if (state.optString("source") == "com.ibasso.music") {
                for (name in listOf("canPlayNativeItem", "canReadQueue")) {
                    if (all.has(name)) controls.put(name, all.get(name))
                }
            }
            compact.put("capabilities", controls)
        }
        StateSample(compact, position, updatedAt)
    }

    private companion object {
        val WATCH_FIELDS = arrayOf("source", "sourceEpoch", "title", "artist", "album",
            "duration", "position", "playbackSpeed", "playing", "playbackState", "mangoAdjacent",
            "outputRevision", "volume", "accessError")
        val WATCH_ACTIONS = arrayOf("canPlay", "canPause", "canNext", "canPrevious",
            "restartCurrent", "canAdjustVolume")
    }
}

/**
 * Delivery history belongs to one authorized connection. A new grant or a
 * refresh on another screen must never move this controller's baseline.
 */
class StateChanges(val watchUpdates: Boolean = false) {
    private var previous: StateSample.Key? = null
    private var revision: String? = null
    private var idle = false

    fun dim() {
        if (watchUpdates) idle = true
    }

    private fun view(sample: StateSample) = if (watchUpdates) sample.watch else sample

    /** Explicit replies always carry a fresh sample, even when the wrist dims. */
    fun full(sample: StateSample): JSONObject = deliver(view(sample))

    private fun deliver(sample: StateSample): JSONObject {
        if (watchUpdates && previous != sample.key) revision = UUID.randomUUID().toString().replace("-", "")
        previous = sample.key
        if (!watchUpdates) return sample.state
        // Never put a lease's revision in another remote's state.
        return JSONObject(sample.state, sample.state.keys().asSequence().toList().toTypedArray())
            .put("watchRevision", revision)
    }

    /** A wake can reuse only the exact state this link already has, plus live progress. */
    fun read(sample: StateSample, known: String?): JSONObject {
        idle = false
        val state = full(sample)
        if (known != null && known == revision && state.has("position")) {
            return JSONObject().put("watchRevision", known).put("position", state.get("position"))
        }
        return JSONObject().put("state", state)
    }

    fun push(sample: StateSample): JSONObject? {
        if (idle) return null
        val current = view(sample)
        return if (previous == current.key) null else deliver(current)
    }
}
