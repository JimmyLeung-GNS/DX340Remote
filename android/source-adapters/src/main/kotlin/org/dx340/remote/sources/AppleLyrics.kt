package org.dx340.remote.sources

import java.security.MessageDigest

/** Semantic checks for an explicit, temporary view of Apple Music's lyric panel.
 * No text search, scrolling, account access or private files. */
object AppleLyrics {
    private const val PREFIX = "com.apple.android.music:id/"
    data class Track(val key: String, val title: String, val artist: String)
    data class Panel(val mini: String?, val lyrics: String?, val selected: Boolean,
                     val container: String?, val lines: List<String>, val credit: String?,
                     val expanded: Boolean = false, val timedLines: Map<String, TimedLine> = emptyMap())
    data class TimedLine(val parts: List<String>, val translation: String?)
    data class Display(val text: String, val credit: String?, val excerpt: Boolean)

    private const val LABEL = "android.widget.TextView"
    private const val WORD_ROW = PREFIX + "karaoke_lyrics_line_container"
    private const val LINE_ROW = PREFIX + "song_lyrics_line_container"
    private const val LINE = PREFIX + "song_lyrics_line"
    private const val WORD = PREFIX + "song_lyrics_word"
    private const val TRANSLATION = PREFIX + "lyrics_translation_line"
    private val groups = setOf(PREFIX + "karaoke_line_flexbox",
        PREFIX + "lyrics_pronunciation_vertical_container", PREFIX + "lyrics_no_break_container")
    private val groupTypes = setOf("android.view.ViewGroup", "android.widget.LinearLayout",
        "androidx.constraintlayout.widget.ConstraintLayout")
    private val labels = setOf(LINE, PREFIX + "writers_credits_line", WORD, TRANSLATION)
    private val masked = labels + groups + setOf(WORD_ROW, LINE_ROW,
        PREFIX + "pronunciation_word", PREFIX + "lyrics_pronunciation_line")

    /** One traversal, parents first. Mask the entire panel (including phonetics,
     * wrapper descriptions and unknown future children) from normal UI trees.
     * Only an explicit read may evaluate a lyric label's text. */
    class TextCapture(private val requested: Boolean) {
        private val panel = mutableSetOf<String>()
        private val values = mutableMapOf<String, String>()
        private var remaining = 18000 + 512
        val text: Map<String, String> get() = values

        fun visit(path: String, parent: String?, id: String, value: () -> CharSequence?): Boolean {
            if (id != PREFIX + "lyrics_main_content" && parent !in panel) {
                // An isolated label is still sensitive, but does not start a panel.
                return id in masked
            }
            panel.add(path)
            if (requested && id in labels && remaining > 0) {
                val label = value()
                if (label != null && label.length in 1..minOf(16000, remaining)) {
                    values[path] = label.toString()
                    remaining -= label.length
                }
            }
            return true
        }
    }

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
        val timedLines = mutableMapOf<String, TimedLine>()
        val lines = if (list == null) emptyList() else {
            val children = nodes.groupBy { it.parent }
            children[list.path].orEmpty().mapNotNull { row ->
                when {
                    !row.enabled -> null
                    row.id == LINE && row.className == LABEL -> row.path
                    row.id == LINE_ROW && row.className in groupTypes -> {
                        timedLines[row.path] = wholeLine(children[row.path].orEmpty()) ?: return@mapNotNull null
                        row.path
                    }
                    row.id == WORD_ROW && row.className in groupTypes -> {
                        timedLines[row.path] = wordLine(row, children) ?: return@mapNotNull null
                        row.path
                    }
                    else -> null
                }
            }
        }
        val credit = list?.let { child(it, "writers_credits_line") }?.takeIf {
            it.className == "android.widget.TextView"
        }?.path
        return Panel(null, action.path.takeIf { action.enabled && action.clickable }, action.selected,
            list?.path, lines, credit, expanded = true, timedLines = timedLines)
    }

    // On a line-timed track each RecyclerView row wraps one whole line. A
    // translation must belong to that very row, never to the next one.
    private fun wholeLine(children: List<UiNode>): TimedLine? {
        val line = children.singleOrNull { it.id == LINE } ?: return null
        val translations = children.filter { it.id == TRANSLATION }
        if (!line.enabled || line.className != LABEL || translations.size > 1 ||
            translations.any { !it.enabled || it.className != LABEL }) return null
        return TimedLine(listOf(line.path), translations.singleOrNull()?.path)
    }

    // Accessibility can omit layout-only parents. Walk the named groups in
    // child order, not the service's breadth-first order: a single word can
    // follow a nested group of syllables. Do not mix in pronunciation labels.
    private fun wordLine(row: UiNode, children: Map<String?, List<UiNode>>): TimedLine? {
        val words = mutableListOf<String>()
        var translation: String? = null
        fun collect(parent: UiNode, depth: Int): Boolean {
            if (depth > 3) return false
            for (node in children[parent.path].orEmpty()) {
                when (node.id) {
                    WORD, TRANSLATION -> {
                        if (!node.enabled || node.className != LABEL) return false
                        if (node.id == WORD) words.add(node.path)
                        else if (translation == null) translation = node.path else return false
                    }
                    in groups -> if (!node.enabled || node.className !in groupTypes ||
                        !collect(node, depth + 1)) return false
                }
            }
            return true
        }
        if (!collect(row, 0) || words.isEmpty()) return null
        return TimedLine(words, translation)
    }

    fun display(panel: Panel, text: Map<String, String>): Display? {
        if (panel.container == null || !panel.selected || panel.lines.size !in 1..100) return null
        val lines = panel.lines.map { path ->
            val row = panel.timedLines[path]
            if (row == null) text[path]?.trim()?.takeIf(String::isNotEmpty) ?: return null
            else {
                // Words may be syllables, punctuation or contain their own
                // whitespace. Preserve the displayed boundaries verbatim.
                val line = row.parts.map { text[it] ?: return null }.joinToString("").trim()
                if (line.isEmpty()) return null
                val translation = text[row.translation]?.trim()
                if (translation.isNullOrEmpty() || translation == line) line else "$line\n$translation"
            }
        }
        val value = lines.joinToString("\n")
        if (value.toByteArray().size > 18000 || value.any { it.code < 32 && it !in "\t\n\r" }) return null
        val credit = text[panel.credit]?.trim()?.takeIf { it.isNotEmpty() && it.length <= 512 }
        // A timed panel can expose just a few visible lines. Never label it as
        // the complete song, synthesize a timeline or join different frames.
        return Display(value, credit, panel.timedLines.isNotEmpty() || lines.size != 1 || credit == null || !value.contains('\n'))
    }
}
