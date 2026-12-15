package org.dx340.remote.protocol

/** Rebind only a matching Mango folder page, without replacing its rows or scroll context. */
object MangoRenewal {
    data class Frame(val revision: String, val parent: String, val back: String, val ids: List<String>)

    fun valid(source: String, previous: String, old: Frame, fresh: Frame): Boolean {
        if (source != "com.ibasso.music" || previous != old.revision ||
            old.revision == fresh.revision || old.ids.size != fresh.ids.size) return false
        fun controls(frame: Frame): Set<String>? {
            if (frame.revision.isBlank() || frame.revision.length > 256 || frame.ids.size !in 1..50) return null
            val values = frame.ids + frame.back + listOfNotNull(frame.parent.takeUnless { it == "mango-ui:root" })
            if (values.any { it.length !in 10..128 || !it.startsWith("mango-ui:") ||
                    it == "mango-ui:root" || it == "mango-ui:playlists" }) return null
            return values.toSet().takeIf { it.size == values.size }
        }
        if ((old.parent == "mango-ui:root") != (fresh.parent == "mango-ui:root")) return false
        val used = controls(old) ?: return false
        val renewed = controls(fresh) ?: return false
        return renewed.none { it in used }
    }
}
