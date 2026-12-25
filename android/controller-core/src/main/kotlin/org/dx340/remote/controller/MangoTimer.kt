package org.dx340.remote.controller

import org.json.JSONObject

/** One foreground reader on the current controller lease. No time is cached on the service. */
internal class MangoTimer {
    var visible = false
    var supported = false
        private set
    private var requested = false
    val needsSync get() = supported && visible != requested

    fun reset() {
        supported = false
        requested = false
    }

    fun grant(data: JSONObject) {
        supported = data.opt("mangoTime") == true
    }

    // The reference Android client has no timer listener and retains its existing wire format.
    fun arguments(operation: String, args: JSONObject, listening: Boolean): JSONObject {
        if (operation == "SUBSCRIBE_STATE" && args.opt("mangoTime") == false) {
            requested = false
            return args
        }
        if (!listening || !(operation == "AUTHORIZE" || operation == "REQUEST_CONTROL" ||
                operation == "GET_STATE" && supported)) return args
        requested = visible
        return JSONObject(args.toString()).put("mangoTime", requested)
    }

    // Passive observations never settle a command, change its revision or resend a full snapshot.
    fun observation(reply: JSONObject, state: JSONObject, host: String, sample: String,
                    authorized: Boolean, ageMs: Long): Map<String, Any>? {
        if (!authorized || !supported || !visible || !requested || host.isBlank() || sample.isEmpty() ||
            ageMs !in 0L until 3_000L || reply.opt("v") != 1 || reply.opt("type") != "MANGO_TIME" ||
            reply.opt("id") != "" || reply.opt("hostEpoch") != host) return null
        val data = reply.optJSONObject("data") ?: return null
        val key = state.opt("lyricsClockKey") as? String ?: return null
        if (state.opt("source") != "com.ibasso.music" || (state.opt("sourceEpoch") as? String).isNullOrBlank() ||
            state.opt("playing") != true || state.opt("playbackState") != 3 || !key.matches(clockKey) ||
            data.length() != 2 || data.opt("key") != key) return null
        val duration = milliseconds(state.opt("duration")) ?: return null
        val position = milliseconds(data.opt("position")) ?: return null
        if (duration !in 1L..86_400_000L || position !in 0L..duration || position % 1_000 != 0L) return null
        return mapOf("bridgeVersion" to 1, "kind" to "mangoTime", "key" to key, "position" to position,
            "stateSampleId" to sample, "ageMs" to ageMs, "stale" to false)
    }

    private fun milliseconds(value: Any?) = when (value) {
        is Int -> value.toLong()
        is Long -> value
        else -> null
    }

    private val clockKey = Regex("[a-f0-9]{64}")
}
