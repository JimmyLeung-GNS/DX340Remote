package org.dx340.remote.sources

import org.dx340.remote.sources.ApplePlayerPanel.Page
import org.dx340.remote.sources.ApplePlayerPanel.Panel
import org.dx340.remote.sources.ApplePlayerPanel.Navigation
import org.dx340.remote.sources.ApplePlayerPanel.View
import org.junit.Assert.*
import org.junit.Test

/** Reduced public UI shapes from Apple Music 7.1.0/1635. */
class ApplePlayerPanelTest {
    private val id = "com.apple.android.music:id/"
    private val track = AppleLyrics.Track("live", "Here", "Band")
    private val compose = "androidx.compose.ui.platform.ComposeView"
    private val label = "android.widget.TextView"
    private val group = "android.view.ViewGroup"
    private val list = "androidx.recyclerview.widget.RecyclerView"
    private fun node(path: String, name: String, type: String = group, text: String = "", description: String = "") =
        UiNode(path, path.substringBeforeLast('.', "").ifEmpty { null }, if (name.isEmpty()) "" else id + name,
            text, description, type)
    private val base = listOf(
        node("0", "", "android.widget.FrameLayout"),
        node("0.0", "dialogs_host", compose), node("0.0.0", "", "android.view.View"),
        node("0.1", "top_and_bottom_gradients", compose),
        node("0.4", "player_coordinator")
    )
    private val player = listOf(
        node("0.4.0", "title", label, "Here"),
        node("0.4.1", "subtitle", label, "Band"),
        node("0.4.4", "player_controls"),
        node("0.4.4.4", "player_lyrics", "android.widget.ImageView", description = "View Full Lyrics")
    )
    private val queue = listOf(
        node("0.4.0", "current_player_item", "android.widget.LinearLayout"),
        node("0.4.0.0", "queue_thumbnail_container", "androidx.cardview.widget.CardView", description = "Album Artwork"),
        node("0.4.0.1", "mini_player_title", label, "Here"),
        node("0.4.0.2", "mini_player_subtitle", label, "Band"),
        node("0.4.4", "header_up_next_container"), node("0.4.6", "queue_main_content", list)
    )
    private val up = node("0.3.0", "", "android.view.View", description = "Navigate up.")
    private val bar = listOf(node("0.3", "floating_app_bar_container", compose), up)
    private val playlist = bar + listOf(
        node("0.2", "playlist_fragment_container", "android.widget.ScrollView"),
        node("0.2.2", "recycler_view", list),
        node("0.2.2.0", "collection_list_item"),
        node("0.2.2.0.2", "track_action_button", "android.widget.ImageView", description = "Downloaded Song")
    )
    private val albums = bar + listOf(
        node("0.2", "coordinator", "android.widget.ScrollView"),
        node("0.2.0", "toolbar_title", label, "Albums"),
        node("0.2.2", "library_details_list", "android.widget.GridView")
    )
    private val album = listOf(
        node("0.3", "", compose), up,
        node("0.3.0.0.0", "recycler_view", "android.view.View").copy(count = 24),
        node("0.3.0.0.0.1", "collection_list_item", "android.view.View").copy(clickable = true),
        node("0.3.0.0.0.1.1", "title", label, "Another track"),
        node("0.3.0.0.0.1.2", "", "android.view.View", description = "Downloaded"),
        node("0.3.0.0.0.1.3", "", "android.widget.Button", description = "Song Menu Options").copy(clickable = true)
    )
    private fun categories(library: Boolean): List<UiNode> {
        val names = listOf("Playlists", "Artists", "Albums", "Songs") + if (library) listOf("Downloaded") else emptyList()
        return listOfNotNull(node("0.3", "", compose), up.takeUnless { library },
            node("0.3.1.0", "", label, if (library) "Library" else "Downloaded")
                .copy(id = if (library) "library_header" else ""),
            node("0.3.1.7", "", label, if (library) "Recently Added" else "Recently Downloaded")
                .copy(id = "recently_added_header")) +
            names.mapIndexed { i, name -> node("0.3.1.${i + 1}.1", "", label, name)
                .copy(id = "library_categories-$name") }
    }
    private fun inspect(nodes: List<UiNode>) = ApplePlayerPanel.inspect(7, base + nodes, track)
    // 7.1.0 leaves the lyrics button selected for some tracks with no
    // visible lines. The large title and artist still belong to Now Playing.
    private val image = "android.widget.ImageView"
    private val songs = albums.take(3) + listOf(
        node("0.2.0", "toolbar_title", label, "Songs"),
        node("0.2.2", "library_details_list", list)
    )
    private val emptyLyrics = player.map { it.copy(clickable = true, selected = it.id != id + "player_controls") } +
        listOf(
            node("0.4.4.0", "seek_bar_controls", "android.widget.LinearLayout"),
            node("0.4.4.0.0", "progress", "android.widget.SeekBar"),
            node("0.4.4.2", "play_pause", image, description = "Play").copy(clickable = true),
            node("0.4.4.6", "player_queue", image, description = "Player Queue").copy(clickable = true)
        )

    @Test fun emptyLyricsOverSongsPermitsOnlyNavigationAfterTwoStableSamples() {
        val nodes = songs + emptyLyrics
        val view = requireNotNull(inspect(nodes))
        assertEquals(Page.SECTION, view.page)
        assertEquals("Songs", view.section)
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(base + nodes, true) }
        assertNull(AppleLyrics.inspect(base + nodes, track)?.container)
        val nav = Navigation()
        assertFalse(nav.ready(view, 0))
        assertFalse(nav.ready(view, 199))
        assertTrue(nav.ready(view, 205))
        nav.sent(view)
        assertFalse(nav.ready(view, 1000))
        val next = requireNotNull(inspect(categories(false) + emptyLyrics))
        assertFalse(nav.ready(next, 1200))
        assertTrue(nav.ready(next, 1405))
        nav.sent(next)
        assertFalse(nav.ready(next, 2100))
    }

    @Test fun emptyLyricsRejectsUncertainControlsChangedSongsOrOtherPanels() {
        fun replace(name: String, f: (UiNode) -> UiNode) =
            inspect(songs + emptyLyrics.map { if (it.id == id + name) f(it) else it })
        for (name in listOf("title", "subtitle", "player_controls", "player_lyrics", "seek_bar_controls",
            "progress", "play_pause", "player_queue")) {
            assertNull(name, inspect(songs + emptyLyrics.filterNot { it.id == id + name }))
            assertNull(name, replace(name) { it.copy(enabled = false) })
        }
        assertNull(replace("title") { it.copy(text = "Other") })
        assertNull(replace("subtitle") { it.copy(text = "Other") })
        assertNull(replace("player_lyrics") { it.copy(clickable = false) })
        assertNull(replace("player_queue") { it.copy(selected = true) })
        assertNull(replace("player_queue") { it.copy(description = "Other") })
        assertNull(replace("play_pause") { it.copy(description = "Other") })
        assertNull(replace("play_pause") { it.copy(clickable = false) })
        assertNotNull(replace("play_pause") { it.copy(description = "Pause") })
        for (extra in listOf(node("0.4.9", "current_player_item", "android.widget.LinearLayout"),
            node("0.4.9", "lyrics_main_content", list), node("0.4.9", "queue_main_content", list),
            node("0.4.9", "mini_player_content"), node("0.0.0.0", "message", label),
            node("0.4.4.9", "player_lyrics", image, description = "View Full Lyrics")))
            assertNull(extra.id, inspect(songs + emptyLyrics + extra))
    }

    @Test fun changingFromASelectedEmptyPanelRestartsTheStabilityCheck() {
        val nav = Navigation()
        val empty = requireNotNull(inspect(songs + emptyLyrics))
        val full = requireNotNull(inspect(songs + player))
        assertFalse(nav.ready(empty, 0))
        assertFalse(nav.ready(full, 205))
        assertFalse(nav.ready(empty, 410))
        assertTrue(nav.ready(empty, 615))
        nav.sent(empty)
        val changed = requireNotNull(inspect(categories(false) + player))
        assertFalse(nav.ready(changed, 900))
        assertFalse(nav.ready(changed, 1200))
    }

    @Test fun readsOnlyTheKindOfScreenNeverActionsUnderThePlayer() {
        for ((panel, kind) in listOf(queue to Panel.QUEUE, player to Panel.PLAYER)) {
            for ((nodes, page) in listOf(playlist to Page.PLAYLIST, albums to Page.SECTION,
                album to Page.ALBUM, categories(false) to Page.DOWNLOADED, categories(true) to Page.LIBRARY)) {
                val shape = inspect(nodes + panel)!!
                assertEquals(kind, shape.panel)
                assertEquals(page, shape.page)
                assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(base + nodes + panel, true) }
            }
        }
    }
    @Test fun queueWithVisibleControlsRequiresTheObservedHistoryAndInlineHeading() {
        val inline = queue.filterNot { it.id == id + "header_up_next_container" } + listOf(
            node("0.4.4", "header_history_container"),
            node("0.4.4.0", "header_main_title_textview", label, "History"),
            node("0.4.6.0", "header_up_next_container"),
            node("0.4.6.0.0", "header_main_title_textview", label, "Continue Playing"),
            node("0.4.7", "player_controls"),
            node("0.4.7.6", "player_queue", "android.widget.ImageView", description = "Player Queue")
                .copy(clickable = true, selected = true)
        )
        for (page in listOf(playlist, albums, album, categories(false), categories(true))) {
            assertEquals(Panel.QUEUE, inspect(page + inline)?.panel)
        }
        for (required in inline) assertNull(inspect(playlist + (inline - required)))
        for (change in listOf(inline.last().copy(selected = false), inline.last().copy(clickable = false),
                inline.last().copy(description = "Other"), inline.last().copy(enabled = false)))
            assertNull(inspect(playlist + inline.dropLast(1) + change))
        for (label in listOf("History", "Continue Playing"))
            assertNull(inspect(playlist + inline.map { if (it.text == label) it.copy(text = "Other") else it }))
        assertNull(inspect(playlist + inline.map { if (it.path.startsWith("0.4.6.0"))
            it.copy(path = it.path.replace("0.4.6.0", "0.4.6.1"),
                parent = it.parent?.replace("0.4.6.0", "0.4.6.1")) else it }))
        assertNull(inspect(playlist + inline + node("0.4.9", "player_controls")))
        assertNull(inspect(playlist + inline + node("0.4.8", "lyrics_main_content", list)))
    }

    @Test fun refusesChangedTracksDialogsMissingBadgesAndAmbiguousPages() {
        val match = playlist + queue
        for (bad in listOf(match + node("0.0.0.1", "", label, "Confirm"), match + node("0.5", "message", label),
            match + node("0.4.8", "mini_player_content"), match + node("0.5", "player_coordinator"),
            match + node("0.5", "", "android.widget.Button", "OK"), match + match.last(),
            match + node("0.5", "top_level_library_page", "android.widget.FrameLayout", description = "Library"),
            playlist + queue.dropLast(1), playlist + player.drop(1), queue + playlist.dropLast(1),
            album.dropLast(1) + player, album.filterNot { it.description == "Downloaded" } + player,
            categories(false).dropLast(1) + queue, categories(true).dropLast(1) + player)) assertNull(inspect(bad))
        assertNull(ApplePlayerPanel.inspect(7, base + match, track.copy(artist = "Other")))
        assertNull(ApplePlayerPanel.inspect(7, base + match, track.copy(title = "Other")))
        assertNull(inspect(match.map { if (it.id == id + "queue_main_content") it.copy(enabled = false) else it }))
    }
    // Back revealed a scrolled Library behind Queue. Neither the Library
    // heading nor Playlists was visible. The panel and seek bar also scroll.
    private fun recent(visible: List<String>): List<UiNode> {
        fun box(p: String, button: Boolean = false) =
            node(p, "", "android.view.View").copy(clickable = button)
        val layer = "0.2"
        val list = "$layer.0.0"
        val toolbar = "$layer.0.1"
        val header = if (visible.isEmpty()) 0 else visible.size + 1
        return listOf(
            node(layer, "", compose), box("$layer.0"), box(list).copy(backward = true, forward = true),
            box(toolbar), box("$toolbar.0", true), box("$toolbar.0.0").copy(description = "New Playlist"),
            box("$toolbar.1", true), box("$toolbar.1.0").copy(description = "More Options")
        ) + visible.flatMapIndexed { i, name ->
            listOf(box("$list.$i", true), node("$list.$i.1", "", label, name).copy(id = "library_categories-$name"))
        } + listOfNotNull(node("$list.${visible.size}", "", label, "Recently Added")
            .copy(id = "recently_added_header").takeIf { visible.isNotEmpty() }) +
            listOf("A", "B").flatMapIndexed { i, name ->
                val path = "$list.${header + i}"
                listOf(box(path, true), node("$path.1", "", label, "Record $i"),
                    node("$path.2", "", label, name).copy(id = "recently_added_subtitle-$name"))
            }
    }
    private val partial = listOf("Artists", "Albums", "Songs", "Downloaded", "TV & Movies")

    // The 7.1.0 Library can show a row of three cards, all six categories
    // and the first recent records under an expanded Now Playing sheet.
    private fun withCards(): List<UiNode> {
        val layer = "0.2.0.0"
        val original = recent(listOf("Playlists") + partial)
        fun shifted(path: String): String {
            if (!path.startsWith("$layer.")) return path
            val i = path.removePrefix("$layer.").substringBefore('.')
            return path.replaceFirst("$layer.$i", "$layer.${i.toInt() + 3}")
        }
        val cards = (0..2).flatMap { index ->
            val slot = "$layer.$index"
            listOf(node(slot, "", "android.view.View"),
                node("$slot.0", "", "android.view.View").copy(clickable = true),
                node("$slot.0.0", "", "android.view.View"),
                node("$slot.0.0.0", "", "android.view.View"),
                node("$slot.0.1", "", label, "Card $index"),
                node("$slot.0.2", "", "android.widget.Button"))
        }
        return original.map { it.copy(path = shifted(it.path), parent = it.parent?.let(::shifted)) } + cards
    }

    @Test fun playerOverThreeCardsAndAllCategoriesRequiresTheEntireLibraryShape() {
        val nodes = withCards()
        for (panel in listOf(emptyLyrics, player, queue)) {
            val view = requireNotNull(inspect(nodes + panel))
            assertEquals(Page.LIBRARY, view.page)
            assertEquals(listOf("Playlists") + partial, view.scrolled?.categories)
            assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(base + nodes + panel, true) }
        }
        for (n in nodes.filter { it.path.startsWith("0.2.0.0.") && it.path.split('.')[4] in listOf("0", "1", "2") }) {
            assertNull(n.path, inspect((nodes - n) + emptyLyrics))
            assertNull(n.path, inspect((nodes - n + n.copy(enabled = false)) + emptyLyrics))
            assertNull(n.path, inspect((nodes - n + n.copy(clickable = !n.clickable)) + emptyLyrics))
        }
        for (extra in listOf(node("0.2.0.0.0.0.3", "", "android.view.View"),
            node("0.2.0.0.15", "", "android.widget.Button"), node("0.2.0.0.2.0.2.0", "", label, "Confirm")))
            assertNull(extra.path, inspect(nodes + emptyLyrics + extra))
        for (bad in listOf("Downloaded", "Artists", "Playlists", "TV & Movies", "Recently Added", "Card 0")) {
            assertNull(bad, inspect(nodes.map { if (it.text == bad) it.copy(text = "") else it } + emptyLyrics))
        }
        assertNull(inspect(nodes.map { if (it.className == "android.widget.Button") it.copy(description = "OK") else it } + emptyLyrics))
    }

    @Test fun changingCardsBehindThePanelRestartsConfirmationAndCannotRepeatBack() {
        val nav = Navigation()
        val nodes = withCards()
        val initial = requireNotNull(inspect(nodes + emptyLyrics))
        val updated = requireNotNull(inspect(nodes.map { if (it.text == "Card 0") it.copy(text = "Different") else it } + emptyLyrics))
        assertFalse(nav.ready(initial, 0))
        assertFalse(nav.ready(updated, 215))
        assertTrue(nav.ready(updated, 430))
        nav.sent(updated)
        assertFalse(nav.ready(initial, 650))
        assertFalse(nav.ready(initial, 865))
    }

    @Test fun queueOverScrolledLibraryRequiresMoreThanTheDownloadedLabel() {
        val panel = queue.map { if (it.id == id + "queue_main_content") it.copy(backward = true) else it } +
            node("0.4.8", "progress", "android.widget.SeekBar").copy(backward = true)
        for (labels in listOf(partial, listOf("TV & Movies"), emptyList())) {
            val nodes = recent(labels) + panel
            val view = requireNotNull(inspect(nodes))
            assertEquals(Page.LIBRARY, view.page)
            assertEquals(Panel.QUEUE, view.panel)
            assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(base + nodes, true) }
        }
    }

    @Test fun refuseAnUnverifiedGridOrOtherPanelOnAListScrolledBehindThePlayer() {
        val visible = recent(partial)
        val sample = visible + queue
        for (n in visible.filterNot { it.text.startsWith("Record ") }) {
            assertNull(n.path, inspect(sample - n))
            assertNull(n.path, inspect(sample + n))
            assertNull(n.path, inspect(sample - n + n.copy(enabled = false)))
        }
        for (extra in listOf(up, node("0.7", "message", label),
            node("0.2.0.0.9", "", label, "Library").copy(id = "library_header"),
            node("0.2.0.0.9", "", label, "Recently Downloaded").copy(id = "recently_added_header"),
            node("0.2.0.5", "", "android.view.View").copy(backward = true),
            node("0.2.0.0.9", "library_details_list", list),
            node("0.2.0.0.9", "", "android.widget.Button", "OK"),
            node("0.2.0.0.9", "", "android.view.View", description = "Confirm").copy(clickable = true),
            node("0.2.0.0.9", "", label, "Another tab").copy(id = "library_categories-Another tab"))) {
            assertNull(extra.path, inspect(sample + extra))
        }
        for (bad in listOf(partial.dropLast(1), partial.reversed(), listOf("Downloads", "TV & Movies"))) {
            assertNull(inspect(recent(bad) + queue))
        }
        assertNull(inspect(visible + queue.dropLast(1)))
        assertNull(ApplePlayerPanel.inspect(7, base + sample, track.copy(title = "Other song")))
    }

    @Test fun requireConsecutiveSamplesEvenWhenTheCoveredScreenIsMoving() {
        val nav = Navigation()
        val previous = requireNotNull(inspect(categories(false) + queue))
        val current = requireNotNull(inspect(recent(partial) + queue))
        val changed = requireNotNull(inspect(recent(emptyList()) + queue))
        val moved = requireNotNull(inspect(recent(partial).map {
            if (it.text == "Record 1") it.copy(text = "Next record") else it
        } + queue))
        assertFalse(nav.ready(previous, 0))
        assertTrue(nav.ready(previous, 201))
        nav.sent(previous)
        assertFalse(nav.ready(current, 500))
        assertFalse(nav.ready(moved, 701))
        assertFalse(nav.ready(current, 902))
        assertFalse(nav.ready(current.copy(track = "other"), 1103))
        assertFalse(nav.ready(current, 1304))
        assertFalse(nav.ready(changed, 1505))
        assertTrue(nav.ready(changed, 1706))
        nav.sent(changed)
        assertFalse(nav.ready(current, 2007))
        assertFalse(nav.ready(current, 2208))
    }

    @Test fun oneBackPerStableSuccessivePageNeverRepeatedOnDelayOrContextChanges() {
        val nav = Navigation()
        fun accept(view: View) {
            assertFalse(nav.ready(view, 0))
            assertFalse(nav.ready(view, 199))
            assertTrue(nav.ready(view, 200))
            nav.sent(view)
            assertFalse(nav.ready(view, 5000))
        }
        accept(inspect(playlist + queue)!!)
        assertTrue(nav.started)
        assertFalse(nav.sameWindow(8))
        val section = inspect(albums + queue)!!.copy(section = "Playlists")
        for (bad in listOf(section.copy(panel = Panel.PLAYER), section.copy(track = "new"),
            section.copy(window = 9), section.copy(section = "Albums"), inspect(categories(true) + queue)!!)) {
            assertFalse(nav.ready(bad, 10))
            assertFalse(nav.ready(bad, 2000))
        }
        assertFalse(nav.ready(section, 10))
        nav.resetSample()
        assertFalse(nav.ready(section, 500))
        accept(section)
        accept(inspect(categories(false) + queue)!!)
        accept(inspect(categories(true) + queue)!!)
        assertFalse(nav.ready(section, 9000))
    }
}
