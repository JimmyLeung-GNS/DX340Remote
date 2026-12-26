package org.dx340.remote.sources

import org.json.JSONObject
import org.dx340.remote.protocol.MusicLyricCompression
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

    // Browsing, panel lyrics and covers can change as accessibility reconnects.
    // Neither Watch profile should receive those fields or wake for them.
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

    private fun handle(name: String) = (state.opt(name) as? String)?.takeIf(MUSIC_KEY::matches)

    internal val playingMangoKey: String?
        get() = if (state.opt("source") == "com.ibasso.music" &&
            state.opt("playing") == true && state.opt("playbackState") == 3) handle("lyricsClockKey") else null

    // Opt in per connection. The clock identity binds a one-shot iPhone
    // transfer even without folder access. Never include a panel key or text.
    internal val watchWithLyrics by lazy(LazyThreadSafetyMode.NONE) {
        if (state.opt("playbackState") !in setOf(2, 3)) return@lazy watch
        val local = handle("musicLyricsKey")?.takeIf {
            state.optJSONObject("capabilities")?.opt("canReadMusicLyrics") == true
        }
        val clock = handle("lyricsClockKey")
        if (local == null && clock == null) watch else {
            val compact = JSONObject(watch.state, watch.state.keys().asSequence().toList().toTypedArray())
            if (local != null) compact.put("musicLyricsKey", local)
            if (clock != null) compact.put("lyricsClockKey", clock)
            StateSample(compact, position, updatedAt)
        }
    }

    private companion object {
        val MUSIC_KEY = Regex("[a-f0-9]{64}")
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
class StateChanges(val watchUpdates: Boolean = false, private val watchLyrics: Boolean = false,
                   private val musicLyricsZlib: Boolean = false) {
    private var previous: StateSample.Key? = null
    private var revision: String? = null
    private var idle = false

    // The window can change before the coalesced STATE_CHANGED is sent.
    // Bind passive readings to the playback identity queued on this link.
    private var mangoTimeKey: String? = null
    fun canDeliverMangoTime(key: String): Boolean = !idle && key == mangoTimeKey

    /** The lookup may be shared. Each remote gets its own negotiated representation. */
    fun lyricPayload(data: JSONObject): JSONObject {
        if (!musicLyricsZlib || data.opt("format") != "music-lrc" || data.opt("excerpt") != false) return data
        val text = data.opt("text") as? String ?: return data
        val compressed = MusicLyricCompression.pack(text) ?: return data
        return JSONObject().put("key", data.getString("key")).put("format", MusicLyricCompression.FORMAT)
            .put("zlib", compressed).put("excerpt", false).apply {
                if (data.has("version")) put("version", data.getString("version"))
            }
    }

    fun dim() {
        if (watchUpdates) idle = true
    }

    private fun view(sample: StateSample) = when {
        !watchUpdates -> sample
        watchLyrics -> sample.watchWithLyrics
        else -> sample.watch
    }

    /** Explicit replies always carry a fresh sample, even when the wrist dims. */
    fun full(sample: StateSample): JSONObject = deliver(view(sample))

    private fun deliver(sample: StateSample): JSONObject {
        if (watchUpdates && previous != sample.key) revision = UUID.randomUUID().toString().replace("-", "")
        previous = sample.key
        mangoTimeKey = sample.playingMangoKey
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
