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

    private val row = "0.1.4.0"
    private val karaoke = list.dropLast(2) + listOf(
        node(row, "karaoke_lyrics_line_container", cls = "android.view.ViewGroup"),
        node("0.1.4.1", "writers_credits_line"))

    @Test fun sixWrappedRowsAfterSongChangeUseNewHeaderAndDocumentOrder() {
        // Same breadth-first shape observed on the DX340 at the start of a
        // line-timed song, with a different layout from the preceding song.
        val next = AppleLyrics.track("e", "Sample B", "Artist B", "Example", 303231, 8)!!
        val header = list.dropLast(2).map { n ->
            when (n.path) {
                "0.1.3.0" -> n.copy(text = next.title)
                "0.1.3.1" -> n.copy(text = next.artist)
                else -> n
            }
        }
        val rows = (0..5).map { node("0.1.4.$it", "song_lyrics_line_container", cls = "android.view.ViewGroup") }
        val children = rows.map { node("${it.path}.0", "song_lyrics_line") }
        val nodes = header + rows + children
        assertNull(AppleLyrics.inspect(nodes, track))
        val capture = AppleLyrics.TextCapture(true)
        for (n in nodes) {
            capture.visit(n.path, n.parent, n.id) {
                check(n in children)
                "Sample ${children.indexOf(n)}"
            }
        }
        val panel = AppleLyrics.inspect(nodes, next)!!
        assertEquals(rows.map { it.path }, panel.lines)
        assertEquals(AppleLyrics.Display((0..5).joinToString("\n") { "Sample $it" }, null, true),
            AppleLyrics.display(panel, capture.text))
        assertNull(AppleLyrics.display(panel, capture.text - children[1].path))
        assertNull(AppleLyrics.display(AppleLyrics.inspect(nodes - button + button.copy(selected = false), next)!!, capture.text))
    }

    @Test fun wrappedTranslationStaysWithItsLineAndSkipsPhonetics() {
        val next = "0.1.4.1"
        val nodes = list.dropLast(2) + listOf(
            node(row, "song_lyrics_line_container", cls = "android.view.ViewGroup"),
            node(next, "song_lyrics_line_container", cls = "androidx.constraintlayout.widget.ConstraintLayout"),
            node("$row.0", "song_lyrics_line"), node("$row.1", "lyrics_pronunciation_line"),
            node("$row.2", "lyrics_translation_line"), node("$next.0", "song_lyrics_line"),
            node("$next.1", "lyrics_translation_line"), node("0.1.4.2", "lyrics_translation_line"))
        val values = mapOf("$row.0" to "Sample A", "$row.1" to "unused", "$row.2" to "測試 A",
            "$next.0" to "Sample B", "$next.1" to "Sample B", "0.1.4.2" to "unrelated")
        assertEquals(AppleLyrics.Display("Sample A\n測試 A\nSample B", null, true),
            AppleLyrics.display(AppleLyrics.inspect(nodes, track)!!, values))
    }

    @Test fun onlyOneEnabledLineInAnExpectedWrapperCanSupplyText() {
        val wrapper = node(row, "song_lyrics_line_container", cls = "android.view.ViewGroup")
        val line = node("$row.0", "song_lyrics_line")
        val translation = node("$row.1", "lyrics_translation_line")
        val values = mapOf("$row.0" to "sample", "$row.1" to "translated", "$row.2" to "second")
        for (invalid in listOf(
            listOf(wrapper, translation),
            listOf(wrapper.copy(enabled = false), line),
            listOf(wrapper.copy(id = "other:id/song_lyrics_line_container"), line),
            listOf(wrapper.copy(className = "android.widget.Button"), line),
            listOf(wrapper, line.copy(enabled = false)),
            listOf(wrapper, line.copy(id = "other:id/song_lyrics_line")),
            listOf(wrapper, line.copy(className = "android.widget.EditText")),
            listOf(wrapper, line, line.copy(path = "$row.2")),
            listOf(wrapper, line, translation, translation.copy(path = "$row.2")),
            listOf(wrapper, line, translation.copy(enabled = false)),
            listOf(wrapper, node("$row.1", "unrelated"), line.copy(parent = "$row.1")))) {
            val panel = AppleLyrics.inspect(list.dropLast(2) + invalid, track)!!
            assertNull(AppleLyrics.display(panel, values))
        }
        val panel = AppleLyrics.inspect(list.dropLast(2) + listOf(wrapper, line, list.last()), track)!!
        assertTrue(AppleLyrics.display(panel, mapOf("$row.0" to "Example\npart two",
            "0.1.4.1" to "Sample credit"))!!.excerpt)
    }

    @Test fun lineWrappersAndPronunciationArePrivateEvenWhenDetached() {
        for (requested in listOf(false, true)) {
            val capture = AppleLyrics.TextCapture(requested)
            for (id in listOf("song_lyrics_line_container", "lyrics_pronunciation_line", "song_lyrics_line")) {
                assertTrue(capture.visit("0.9", "0", prefix + id) { fail(); "" })
            }
            assertTrue(capture.visit("0.1", "0", prefix + "lyrics_main_content") { fail(); "" })
            assertTrue(capture.visit("0.1.0", "0.1", prefix + "song_lyrics_line_container") { fail(); "" })
            assertTrue(capture.visit("0.1.0.1", "0.1.0", prefix + "lyrics_pronunciation_line") { fail(); "" })
            assertTrue(capture.visit("0.1.0.0", "0.1.0", prefix + "song_lyrics_line") {
                assertTrue(requested)
                "Sample"
            })
            assertEquals(if (requested) mapOf("0.1.0.0" to "Sample") else emptyMap<String, String>(), capture.text)
        }
    }

    @Test fun wordTimingKeepsDocumentOrderAndOnlyTheVisibleTranslation() {
        // The service walks breadth first. In this layout, the last word is
        // encountered before the first two. No song text is used in fixtures.
        val group = "$row.0"
        val nodes = karaoke + listOf(
            node(group, "karaoke_line_flexbox", cls = "android.view.ViewGroup"),
            node("$group.0", "lyrics_pronunciation_vertical_container", cls = "android.widget.LinearLayout"),
            node("$group.1", "lyrics_pronunciation_vertical_container", cls = "android.widget.LinearLayout"),
            node("$group.2", "lyrics_translation_line"),
            node("$group.0.0", "lyrics_no_break_container", cls = "android.widget.LinearLayout"),
            node("$group.0.1", "pronunciation_word"),
            node("$group.1.0", "song_lyrics_word"),
            node("$group.0.0.0", "song_lyrics_word"),
            node("$group.0.0.1", "song_lyrics_word"))
        val values = mapOf("$group.0.0.0" to "測", "$group.0.0.1" to "試", "$group.1.0" to " 123",
            "$group.0.1" to "ignore", "$group.2" to "Test 123", "0.1.4.1" to "Example")
        val panel = AppleLyrics.inspect(nodes, track)!!
        assertEquals(AppleLyrics.Display("測試 123\nTest 123", "Example", true), AppleLyrics.display(panel, values))
        assertNull(AppleLyrics.display(panel, values - "$group.0.0.1"))
        assertNull(AppleLyrics.display(panel, values + ("$group.1.0" to "a\u0000b")))
        assertNull(AppleLyrics.display(panel, values + ("$group.2" to "測".repeat(6001))))
        assertNull(AppleLyrics.inspect(nodes, track.copy(artist = "Other")))
        assertNull(AppleLyrics.display(AppleLyrics.inspect(nodes - button + button.copy(selected = false), track)!!, values))
    }

    @Test fun flattenedWordsSyllablesAndRowsNeverPickUpUnrelatedText() {
        val next = "0.1.4.2"
        val nodes = karaoke + listOf(
            node(next, "karaoke_lyrics_line_container", cls = "android.view.ViewGroup"),
            node("$row.0", "song_lyrics_word"), node("$row.1", "song_lyrics_word"),
            node("$row.2", "song_lyrics_word"), node("$row.3", "lyrics_translation_line"),
            node("$row.4", "unrelated", cls = "android.view.ViewGroup"),
            node("$next.0", "song_lyrics_word"), node("0.1.4.3", "song_lyrics_word"),
            node("$row.4.0", "song_lyrics_word"), node("0.9.1", "song_lyrics_word"))
        val data = mapOf("$row.0" to "Ex", "$row.1" to "am", "$row.2" to "ple 1", "$row.3" to "Example 1",
            "$next.0" to "Example 2", "$row.4.0" to "hidden", "0.1.4.3" to "wrong", "0.9.1" to "outside")
        val panel = AppleLyrics.inspect(nodes, track)!!
        assertEquals(AppleLyrics.Display("Example 1\nExample 2", null, true), AppleLyrics.display(panel, data))
    }

    @Test fun noTextFromAmbiguousOrUnverifiedWordRows() {
        val word = node("$row.0", "song_lyrics_word")
        val translation = node("$row.1", "lyrics_translation_line")
        val data = mapOf("$row.0" to "sample", "$row.1" to "translated", "$row.2" to "second")
        for (extra in listOf(
            listOf(translation), listOf(word.copy(enabled = false)),
            listOf(word.copy(className = "android.widget.Button")),
            listOf(word.copy(id = "other.app:id/song_lyrics_word")),
            listOf(word, translation, node("$row.2", "lyrics_translation_line")))) {
            assertNull(AppleLyrics.display(AppleLyrics.inspect(karaoke + extra, track)!!, data))
        }
    }

    @Test fun normalReadsMaskWholePanelAndNeverCollectWordOrTranslationValues() {
        for (requested in listOf(false, true)) {
            val capture = AppleLyrics.TextCapture(requested)
            assertFalse(capture.visit("0", null, prefix + "player_coordinator") { fail(); "" })
            assertTrue(capture.visit("0.1", "0", prefix + "lyrics_main_content") { fail(); "" })
            assertTrue(capture.visit("0.1.0", "0.1", prefix + "karaoke_lyrics_line_container") { fail(); "" })
            assertTrue(capture.visit("0.1.0.1", "0.1.0", prefix + "pronunciation_word") { fail(); "" })
            assertTrue(capture.visit("0.1.0.2", "0.1.0", "") { fail(); "" })
            assertTrue(capture.visit("0.1.0.3", "0.1.0", prefix + "song_lyrics_word") { assertTrue(requested); "Example" })
            assertTrue(capture.visit("0.1.0.4", "0.1.0", prefix + "lyrics_translation_line") { assertTrue(requested); "範例" })
            assertTrue(capture.visit("0.2", "0", prefix + "song_lyrics_word") { fail(); "" })
            assertTrue(capture.visit("0.2.0", "0.2", prefix + "song_lyrics_word") { fail(); "" })
            assertFalse(capture.visit("0.3", "0", prefix + "player_lyrics") { fail(); "" })
            assertEquals(if (requested) mapOf("0.1.0.3" to "Example", "0.1.0.4" to "範例") else emptyMap(), capture.text)
        }
    }
    @Test fun captureDoesNotTruncateManyTokensOrReturnAnOverBudgetRow() {
        val panel = "0.1.4"
        val capture = AppleLyrics.TextCapture(true)
        capture.visit(panel, "0.1", prefix + "lyrics_main_content") { fail(); "" }
        capture.visit(row, panel, prefix + "karaoke_lyrics_line_container") { fail(); "" }
        val labels = (0..109).map { index ->
            val path = "$row.$index"
            capture.visit(path, row, prefix + "song_lyrics_word") { "測" }
            node(path, "song_lyrics_word")
        }
        val view = AppleLyrics.inspect(karaoke + labels, track)!!
        assertEquals("測".repeat(110), AppleLyrics.display(view, capture.text)?.text)
        capture.visit("$row.110", row, prefix + "song_lyrics_word") { "X".repeat(16000) }
        capture.visit("$row.111", row, prefix + "song_lyrics_word") { "Y".repeat(3000) }
        assertFalse(capture.text.containsKey("$row.111"))
        val tooLarge = AppleLyrics.inspect(karaoke + labels +
            node("$row.110", "song_lyrics_word") + node("$row.111", "song_lyrics_word"), track)!!
        assertNull(AppleLyrics.display(tooLarge, capture.text))
    }
}
