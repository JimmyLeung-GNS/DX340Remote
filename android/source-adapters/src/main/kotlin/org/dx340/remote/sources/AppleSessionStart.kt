package org.dx340.remote.sources

/** Only a first controller attached to the exact controller-less epoch can
 * interrupt a fresh section read with a request to start a NEW read. */
internal class AppleSessionStart {
    private var transition: Pair<String, String>? = null

    private var pendingWake: String? = null
    private data class Opening(val parent: String, val epoch: String, val generation: Long, val at: Long)
    private var opening: Opening? = null

    fun attached(before: String, after: String, replacing: Boolean) {
        pendingWake = null
        opening = null
        transition = if (!replacing && before != after) before to after else null
    }

    fun interrupted(parent: String?, page: Int, revision: String?, before: String, after: String,
                    generation: Long, now: Long): Boolean {
        val match = page == 0 && revision == null && transition == (before to after) &&
            parent in setOf("apple-downloads:Playlists", "apple-downloads:Albums", "apple-downloads:Artists", "apple-downloads:Songs")
        if (match) {
            transition = null
            pendingWake = after
            opening = Opening(requireNotNull(parent), after, generation, now)
        }
        return match
    }

    // The first return from the background can recreate Apple Music 7.1.
    // Only the same section's immediate read may settle that initial window.
    // Any intervening read retires the opportunity. No row is kept here.
    fun takeOpening(parent: String?, page: Int, revision: String?, epoch: String, generation: Long, now: Long): Boolean {
        val original = opening ?: return false
        opening = null
        return original.epoch == epoch && original.generation == generation && original.parent == parent &&
            page == 0 && revision == null && now - original.at in 0L..4000L
    }

    // A first return from sleep can replace the entire Apple activity. Ask
    // for a read before a direct tap, once, in that same source epoch.
    fun needsPageCheck(epoch: String, asleep: Boolean) = asleep && epoch == pendingWake

    fun readAfterWake(epoch: String) {
        if (pendingWake == epoch) pendingWake = null
    }
}
