package org.dx340.remote.sources

import org.json.JSONObject

/** Installation and app version are independent. Neither implies playback support. */
internal data class SourceApp(
    val enabled: Boolean?,
    val version: String?,
    val code: Long,
    val updated: Long
) {
    val available get() = enabled == true
    val availability get() = when (enabled) {
        true -> "available"
        false -> "disabled"
        null -> "missing"
    }
    val versionLabel get() = if (enabled == null) "not installed" else version?.takeIf { it.isNotBlank() } ?: "unknown"
    fun reason(name: String) = if (enabled == false) "$name is disabled on this player." else "$name is unavailable on this player."
    fun unavailableCapabilities(name: String): JSONObject {
        check(!available)
        return JSONObject().put("canPlay", false).put("canBrowse", false)
            .put("canReadQueue", false).put("canPlayItem", false)
            .put("canAdjustVolume", false).put("reason", reason(name))
    }

    companion object { val missing = SourceApp(null, null, 0, 0) }
}

/** Read the allowlist at discovery boundaries, never from a routine state callback. */
internal class SourceApps(private val packages: List<String>, private val read: (String) -> SourceApp?) {
    private fun lookup(id: String) = try { read(id) ?: SourceApp.missing } catch (_: Exception) { SourceApp.missing }
    private val current = packages.associateWithTo(mutableMapOf(), ::lookup)
    operator fun get(id: String): SourceApp = current[id] ?: SourceApp.missing

    fun refresh(only: String? = null): Set<String> {
        val changed = mutableSetOf<String>()
        for (id in packages) {
            if (only != null && id != only) continue
            val next = lookup(id)
            if (current.put(id, next) != next) changed += id
        }
        return changed
    }
}
