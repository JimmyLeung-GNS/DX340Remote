package org.dx340.remote.controller

import org.json.JSONObject
import org.dx340.remote.protocol.MusicLyricCompression

/** Verify identity and the complete file before passing text to the reader. */
internal fun lyricReply(type: String, data: JSONObject, key: String, musicFile: Boolean = false,
                        version: String? = null): JSONObject {
    if (type == "RESULT" && !data.has("code") && data.opt("key") == key) {
        if (data.opt("format") != MusicLyricCompression.FORMAT && !data.has("zlib")) return data
        val sameVersion = if (version == null) !data.has("version") else data.opt("version") == version
        if (musicFile && version != "list" && data.opt("format") == MusicLyricCompression.FORMAT &&
            data.opt("excerpt") == false && sameVersion &&
            data.length() == (if (version == null) 4 else 5)) {
            val text = (data.opt("zlib") as? String)?.let(MusicLyricCompression::unpack)
            if (text != null) {
                return JSONObject().put("key", key).put("format", "music-lrc").put("text", text)
                    .put("excerpt", false).apply { if (version != null) put("version", version) }
            }
        }
        return JSONObject().put("code", "INVALID_LYRICS")
    }
    if (type == "ERROR" && data.length() == 1 && data.opt("code") is String) return data
    return JSONObject().put("code", "EXPIRED_ITEM")
}
