package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class AppleLyricsTest {
    private val prefix = "com.apple.android.music:id/"
    private val track = AppleLyrics.track("e", "Test", "Group", "Record", 140000, 7)!!
    private fun node(path: String, id: String, text: String = "", cls: String = "android.widget.TextView") =
        UiNode(path, path.substringBeforeLast('.'), prefix + id, text = text, className = cls)
    private val coordinator = node("0.1", "player_coordinator", cls = "android.view.ViewGroup")
    private val mini = listOf(coordinator,
        node("0.1.0", "mini_player_content", cls = "android.view.ViewGroup").copy(clickable = true),
        node("0.1.0.0", "mini_player_title", "Test"), node("0.1.0.1", "mini_player_artist", "Group"))
    private val controls = node("0.1.2", "player_controls", cls = "android.view.ViewGroup")
    private val button = node("0.1.2.0", "player_lyrics", cls = "android.widget.ImageView")
        .copy(description = "View Full Lyrics", clickable = true, selected = true)
    private val list = listOf(coordinator, controls, button, node("0.1.3", "current_player_item"),
        node("0.1.3.0", "mini_player_title", "Test"), node("0.1.3.1", "mini_player_subtitle", "Group"),
        node("0.1.4", "lyrics_main_content", cls = "androidx.recyclerview.widget.RecyclerView"),
        node("0.1.4.0", "song_lyrics_line"), node("0.1.4.1", "writers_credits_line"))

    @Test fun digestBindsEpochAndExactQueueOccurrence() {
        assertTrue(track.key.matches(Regex("[a-f0-9]{64}")))
        assertEquals(track, AppleLyrics.track("e", "Test", "Group", "Record", 140000, 7))
        assertNotEquals(track, AppleLyrics.track("f", "Test", "Group", "Record", 140000, 7))
        assertNotEquals(track, AppleLyrics.track("e", "Test", "Group", "Record", 140000, 8))
        assertNotEquals(track, AppleLyrics.track("e", "Test", "Group", "Record", 140001, 7))
        assertNull(AppleLyrics.track("e", "Test", "", "Record", 140000, 7))
        assertNull(AppleLyrics.track("e", "x".repeat(512), "Group", "Record", 140000, 7))
    }
    @Test fun onlyExactTitleArtistAndUnambiguousControls() {
        assertEquals("0.1.0", AppleLyrics.inspect(mini, track)?.mini)
        assertNull(AppleLyrics.inspect(mini + controls, track))
        assertNull(AppleLyrics.inspect(mini + mini.last(), track))
        assertNull(AppleLyrics.inspect(mini.dropLast(1) + mini.last().copy(text = "Other"), track))
        assertNull(AppleLyrics.inspect(list + UiNode("0.8", "0", "android:id/message"), track))
        assertNull(AppleLyrics.inspect(list - button + button.copy(description = "Other"), track))
        assertNull(AppleLyrics.inspect(list, track.copy(title = "Different")))
        val disabled = AppleLyrics.inspect(list - button + button.copy(enabled = false, selected = false), track)!!
        assertTrue(disabled.expanded)
        assertNull(disabled.lyrics)
        assertTrue(disabled.lines.isEmpty())
    }
    @Test fun textComesOnlyFromWhitelistedDirectChildrenAndIsBounded() {
        val panel = AppleLyrics.inspect(list + node("0.9.0", "song_lyrics_line"), track)!!
        val values = mapOf("0.1.4.0" to "sample 1\nsample 2", "0.1.4.1" to "credit", "0.9.0" to "ignored")
        assertEquals(AppleLyrics.Display("sample 1\nsample 2", "credit", false), AppleLyrics.display(panel, values))
        assertTrue(AppleLyrics.display(panel, values - "0.1.4.1")!!.excerpt)
        assertNull(AppleLyrics.display(panel, values - "0.1.4.0"))
        assertNull(AppleLyrics.display(panel, values + ("0.1.4.0" to "詞".repeat(6001))))
        assertNull(AppleLyrics.display(panel, values + ("0.1.4.0" to "a\u0000b")))
        assertNull(AppleLyrics.display(panel.copy(selected = false), values))
        val many = panel.copy(lines = listOf("a", "b"))
        assertTrue(AppleLyrics.display(many, mapOf("a" to "test1", "b" to "test2"))!!.excerpt)
    }
}
