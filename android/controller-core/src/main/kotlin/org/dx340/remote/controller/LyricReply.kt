package org.dx340.remote.controller

import org.json.JSONObject

/** Only an explicit miss may open Apple Music after a local lookup. Do not
 * collapse a wrong song, malformed error or unexpected reply into that miss. */
internal fun lyricReply(type: String, data: JSONObject, key: String): JSONObject {
    if (type == "RESULT" && !data.has("code") && data.opt("key") == key) return data
    if (type == "ERROR" && data.length() == 1 && data.opt("code") is String) return data
    return JSONObject().put("code", "EXPIRED_ITEM")
}
