package org.dx340.remote.protocol

/** Rebind only a matching Mango folder or Apple Music page, without replacing its rows or scroll context. */
object MangoRenewal {
    data class Frame(val revision: String, val parent: String, val back: String, val ids: List<String>, val previousId: String? = null)

    fun valid(source: String, previous: String, old: Frame, fresh: Frame): Boolean {
        val apple = source == "com.apple.android.music"
        val prefix = if (apple) "ui:" else "mango-ui:"
        val end = if (apple) "ui:current" else "mango-ui:root"
        if ((!apple && source != "com.ibasso.music") || previous != old.revision ||
            old.revision == fresh.revision || old.ids.size != fresh.ids.size ||
            (old.previousId == null) != (fresh.previousId == null)) return false
        fun controls(frame: Frame): Set<String>? {
            if (frame.revision.isBlank() || frame.revision.length > 256 || frame.ids.size !in 1..50) return null
            val values = frame.ids + frame.back + listOfNotNull(frame.parent.takeUnless { it == end }, frame.previousId)
            if (values.any { it.length !in 10..128 || !it.startsWith(prefix) ||
                    it == end || it == "mango-ui:playlists" }) return null
            return values.toSet().takeIf { it.size == values.size }
        }
        if ((old.parent == end) != (fresh.parent == end)) return false
        val used = controls(old) ?: return false
        val renewed = controls(fresh) ?: return false
        return renewed.none { it in used }
    }
}
