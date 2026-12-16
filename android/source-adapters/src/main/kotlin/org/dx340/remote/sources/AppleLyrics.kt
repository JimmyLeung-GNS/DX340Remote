package org.dx340.remote.sources

import java.security.MessageDigest

/** Semantic checks for an explicit, temporary view of Apple Music's lyric panel.
 * No text search, scrolling, account access or private files. */
object AppleLyrics {
    private const val PREFIX = "com.apple.android.music:id/"
    data class Track(val key: String, val title: String, val artist: String)
    data class Panel(val mini: String?, val lyrics: String?, val selected: Boolean,
                     val container: String?, val lines: List<String>, val credit: String?,
                     val expanded: Boolean = false)
    data class Display(val text: String, val credit: String?, val excerpt: Boolean)

    fun track(epoch: String, title: String, artist: String, album: String, duration: Long, item: Long): Track? {
        if (title.isBlank() || artist.isBlank() || epoch.isBlank() || title.length > 511 || artist.length > 511) return null
        // The key changes on a source/queue change, but never for a position tick.
        val digest = MessageDigest.getInstance("SHA-256")
        for (field in listOf(epoch, title, artist, album, duration.toString(), item.toString())) {
            digest.update(field.length.toString().toByteArray())
            digest.update(':'.code.toByte())
            digest.update(field.toByteArray())
        }
        return Track(digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }, title, artist)
    }

    fun inspect(nodes: List<UiNode>, track: Track): Panel? {
        if (nodes.size > 400 || nodes.map { it.path }.distinct().size != nodes.size ||
            nodes.any { it.id == PREFIX + "message" || it.id == "android:id/message" }) return null
        val coordinator = nodes.singleOrNull { it.id == PREFIX + "player_coordinator" &&
            it.className == "android.view.ViewGroup" } ?: return null
        fun child(parent: UiNode, name: String) = nodes.singleOrNull {
            it.parent == parent.path && it.id == PREFIX + name && it.enabled
        }
        fun matches(parent: UiNode, title: String, artist: String) =
            child(parent, title)?.let { it.className == "android.widget.TextView" && it.text == track.title } == true &&
            child(parent, artist)?.let { it.className == "android.widget.TextView" && it.text == track.artist } == true
        val mini = child(coordinator, "mini_player_content")
        val controls = child(coordinator, "player_controls")
        if (mini != null) {
            if (controls != null || !mini.clickable || mini.className != "android.view.ViewGroup" ||
                !matches(mini, "mini_player_title", "mini_player_artist")) return null
            return Panel(mini.path, null, false, null, emptyList(), null)
        }
        if (controls == null || controls.className != "android.view.ViewGroup") return null
        val current = child(coordinator, "current_player_item")
        if (current != null) {
            if (!matches(current, "mini_player_title", "mini_player_subtitle")) return null
        } else if (!matches(coordinator, "title", "subtitle")) return null
        val action = nodes.singleOrNull {
            it.parent == controls.path && it.id == PREFIX + "player_lyrics" &&
                it.className == "android.widget.ImageView" && it.description == "View Full Lyrics"
        } ?: return null
        val list = child(coordinator, "lyrics_main_content")?.takeIf {
            it.className == "androidx.recyclerview.widget.RecyclerView" && current != null && action.selected
        }
        val lines = if (list == null) emptyList() else nodes.filter {
            it.parent == list.path && it.id == PREFIX + "song_lyrics_line" &&
                it.className == "android.widget.TextView" && it.enabled
        }.map { it.path }
        val credit = list?.let { child(it, "writers_credits_line") }?.takeIf {
            it.className == "android.widget.TextView"
        }?.path
        return Panel(null, action.path.takeIf { action.enabled && action.clickable }, action.selected,
            list?.path, lines, credit, expanded = true)
    }

    fun display(panel: Panel, text: Map<String, String>): Display? {
        if (panel.container == null || !panel.selected || panel.lines.size !in 1..100) return null
        val lines = panel.lines.map { text[it]?.trim()?.takeIf(String::isNotEmpty) ?: return null }
        val value = lines.joinToString("\n")
        if (value.toByteArray().size > 18000 || value.any { it.code < 32 && it !in "\t\n\r" }) return null
        val credit = text[panel.credit]?.trim()?.takeIf { it.isNotEmpty() && it.length <= 512 }
        // A timed panel can expose just a few visible lines. Never label it as
        // the complete song, synthesize a timeline or join different frames.
        return Display(value, credit, lines.size != 1 || credit == null || !value.contains('\n'))
    }
}
