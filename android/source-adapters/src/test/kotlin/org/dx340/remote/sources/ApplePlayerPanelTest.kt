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
