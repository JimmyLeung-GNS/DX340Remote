package org.dx340.remote.sources

import java.security.MessageDigest

/** Public, non-actionable identity for rows that can move between viewports.
 * An index is only an alignment hint. A tap always requires the current control
 * ID, its exact frame revision and live source validation. */
object LibraryViewport {
    data class Range(val window: Int, val resource: String, val from: Int, val to: Int, val count: Int, val time: Long) {
        fun positions(nodes: List<UiNode>, currentWindow: Int, since: Long): Map<String, Int> {
            if (window != currentWindow || time < since || from !in 0..to || to >= count ||
                count > 1_000_000 || resource !in setOf("com.apple.android.music:id/library_details_list",
                    "com.apple.android.music:id/recycler_view")) return emptyMap()
            val list = nodes.singleOrNull { it.id == resource && it.className == "androidx.recyclerview.widget.RecyclerView" }
                ?: return emptyMap()
            if (resource.endsWith("/recycler_view") && nodes.none {
                it.path == list.parent && it.id == "com.apple.android.music:id/playlist_fragment_container"
            }) return emptyMap()
            val children = nodes.filter { it.parent == list.path }
            if (children.size != to - from + 1 ||
                children.withIndex().any { (n, node) -> node.path != "${list.path}.$n" }) return emptyMap()
            return children.mapIndexed { n, node -> node.path to from + n }.toMap()
        }
    }

    fun key(row: UiRow, identity: String? = null): String {
        val digest = MessageDigest.getInstance("SHA-256")
        // Include full source labels before phone display truncation. No UI path,
        // media URI or raw source position is an action identifier.
        for (field in listOf(row.title, row.subtitle, row.browsable.toString(), row.playable.toString(), identity.orEmpty())) {
            digest.update(field.length.toString().toByteArray())
            digest.update(':'.code.toByte())
            digest.update(field.toByteArray())
        }
        return digest.digest().take(16).joinToString("") { "%02x".format(it.toInt() and 255) }
    }
}
