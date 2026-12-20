package org.dx340.remote.controller

import org.dx340.remote.protocol.MangoRenewal
import org.json.JSONObject

internal object MangoPageUpdate {
    fun apply(library: JSONObject, renewal: JSONObject, source: String, epoch: String): Boolean {
        if (epoch.isEmpty() || library.opt("scopeSource") != source || library.opt("scopeEpoch") != epoch ||
            library.opt("uiAssisted") != true || library.optBoolean("invalidated")) return false
        val items = library.optJSONArray("items") ?: return false
        if (library.has("playlistCheckRevision")) return false
        if (renewal.has("playlistCheckRevision")) {
            // Nothing on the empty screen can renew an action. Preserve the
            // view and permit only a new read of that exact Apple playlist.
            val token = renewal.opt("playlistCheckRevision") as? String ?: return false
            val revision = library.opt("revision") as? String ?: return false
            if (source != "com.apple.android.music" || renewal.length() != 2 ||
                revision.isBlank() || renewal.opt("previousRevision") != revision ||
                token == revision || token == library.opt("viewRevision") ||
                runCatching { java.util.UUID.fromString(token).toString() }.getOrNull() != token ||
                library.opt("applePlaylistReturn") != true || library.opt("appleLayout") != "tracks" ||
                !library.isNull("appleSection") || library.optBoolean("albumTracks") ||
                library.opt("page") !in listOf(0, 1) || items.length() !in 2..50 ||
                library.opt("playlistPlayId") !is String || library.opt("playlistShuffleId") !is String ||
                library.opt("playlistPlayId") == library.opt("playlistShuffleId")) return false
            library.put("playlistCheckRevision", token)
            return true
        }
        val ids = renewal.optJSONArray("itemIds") ?: return false
        if (items.length() !in 1..50 || ids.length() != items.length()) return false
        val rows = (0 until items.length()).map { items.optJSONObject(it) ?: return false }
        if (listOf(library, renewal).any { !it.isNull("previousId") && it.opt("previousId") !is String }) return false
        val buttons = listOf("playlistPlayId", "playlistShuffleId")
        if (listOf(library, renewal).any { data -> buttons.any { data.has(it) && data.opt(it) !is String } }) return false
        if (buttons.any { library.has(it) } && (library.opt("appleLayout") != "tracks" ||
                !library.isNull("appleSection") || library.optBoolean("albumTracks"))) return false
        val old = MangoRenewal.Frame(library.optString("revision"), library.optString("parent"),
            library.optString("backId"), rows.map { it.optString("id") }, library.opt("previousId") as? String,
            library.opt("playlistPlayId") as? String, library.opt("playlistShuffleId") as? String)
        val fresh = MangoRenewal.Frame(renewal.opt("revision") as? String ?: return false,
            renewal.opt("parent") as? String ?: return false, renewal.opt("backId") as? String ?: return false,
            rows.indices.map { ids.opt(it) as? String ?: return false }, renewal.opt("previousId") as? String,
            renewal.opt("playlistPlayId") as? String, renewal.opt("playlistShuffleId") as? String)
        if (!MangoRenewal.valid(source, renewal.opt("previousRevision") as? String ?: return false, old, fresh)) return false
        // Preserve one presentation scope while retiring every gesture's action identity.
        if (!library.has("viewRevision")) library.put("viewRevision", old.revision)
        if (!library.has("viewParent")) library.put("viewParent", old.parent)
        library.put("revision", fresh.revision).put("parent", fresh.parent).put("backId", fresh.back)
        fresh.previousId?.let { library.put("previousId", it) }
        buttons.forEach { key -> if (renewal.has(key)) library.put(key, renewal.getString(key)) }
        rows.forEachIndexed { n, item -> item.put("id", fresh.ids[n]) }
        return true
    }
}
