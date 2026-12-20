package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.UiNode
import org.junit.Assert.*
import org.junit.Test

class ApplePlaylistCheckTest {
    private val id = "com.apple.android.music:id/"
    private val compose = "androidx.compose.ui.platform.ComposeView"
    private val text = "android.widget.TextView"
    private val group = "android.view.ViewGroup"
    private val image = "android.widget.ImageView"
    private val list = UiNode("0.2.2", "0.2", id + "recycler_view", className = "androidx.recyclerview.widget.RecyclerView")
    private val header = listOf(
        UiNode("0.0", "0", id + "dialogs_host", className = compose),
        UiNode("0.1", "0", id + "top_and_bottom_gradients", className = compose),
        UiNode("0.2", "0", id + "playlist_fragment_container", className = "android.widget.ScrollView", backward = true),
        UiNode("0.3", "0", id + "floating_app_bar_container", className = compose),
        UiNode("0.4", "0", id + "player_coordinator", className = group),
        UiNode("0.5", "0", className = group),
        UiNode("0.5.3", "0.5", id + "top_level_library_page", description = "Library",
            className = "android.widget.FrameLayout", selected = true),
        UiNode("0.3.0", "0.3", className = "android.view.View", clickable = true),
        UiNode("0.3.0.0", "0.3.0", className = "android.view.View", description = "Navigate up."),
        UiNode("0.2.2.0", list.path, id + "collection_page_header", className = group),
        UiNode("0.2.2.0.0", "0.2.2.0", id + "collection_header_title", "My list", className = text),
        UiNode("0.2.2.0.1", "0.2.2.0", id + "collection_header_artist", "Owner", className = text, clickable = true))
    private fun tracks(count: Int) = (1..count).flatMap { i ->
        val row = "0.2.2.$i"
        listOf(UiNode(row, list.path, id + "collection_list_item", className = group, clickable = true),
            UiNode("$row.0", row, id + "title", "Song $i", className = text),
            UiNode("$row.1", row, id + "subtitle", "Artist", className = text),
            UiNode("$row.2", row, id + "track_action_button", description = "Downloaded Song", className = image))
    }
    private val songs = tracks(5)
    private val full = header + list.copy(forward = true) + songs
    private val empty = header + list + listOf(
        UiNode("0.2.2.1", list.path, id + "new_playlist_add_music_container", className = "android.widget.LinearLayout", clickable = true),
        UiNode("0.2.2.1.0", "0.2.2.1", id + "list_left_icon", description = "Add Songs", className = image),
        UiNode("0.2.2.1.1", "0.2.2.1", id + "list_title", "Add Music", className = text))
    private val issued = AppleUiModel.parse(full, true)
    private val child = AppleSectionReturn.Child(1, issued, "Owner", (1..5).toList())

    private fun pinned(nodes: List<UiNode>) = nodes.map {
        if (it.text == "My list") it.copy(text = "Favourite Songs\u00a0\u00a0") else it
    }
    private val first = AppleUiModel.parse(pinned(full), true)
    private val favourites = AppleSectionReturn.Child(0, first, "Owner", (1..5).toList(), starred = true)
    private val all = pinned(header) + list.copy(backward = true) + tracks(7) + listOf(
        UiNode("0.2.2.8", list.path, id + "playlist_footer_container", className = "android.widget.LinearLayout"),
        UiNode("0.2.2.8.0", "0.2.2.8", id + "collection_song_count_and_duration", "7 songs, 31 minutes", className = text))
    private val complete = AppleUiModel.parse(all, true, first)
    private val positions = (1..7).associateBy { "${list.path}.$it" }
    private val missing = pinned(header) + list.copy(forward = true) + listOf(
        UiNode("0.2.2.1", list.path, className = "android.widget.LinearLayout"),
        UiNode("0.2.2.1.0", "0.2.2.1", id + "error_page_title", "No Songs Added", className = text),
        UiNode("0.2.2.1.1", "0.2.2.1", id + "error_page_description", "Songs you favourite will appear here.", className = text))

    private val bar = "0.2.2.0.3"
    private val buttons = listOf(
        UiNode(bar, "0.2.2.0", id + "playback_buttons", className = "android.widget.LinearLayout", clickable = true),
        UiNode("$bar.0", bar, id + "button_shuffle", className = "android.widget.FrameLayout",
            description = "play shuffled", clickable = true),
        UiNode("$bar.1", bar, id + "button_play", className = "android.widget.LinearLayout",
            description = "Play", clickable = true),
        UiNode("$bar.1.0", "$bar.1", id + "button_label", "Play", className = text))
    private val controls = full + buttons

    private inner class AfterShuffle(val initial: Boolean = true) {
        val before = if (initial) first else complete
        val intact = if (initial) pinned(controls) else all + buttons
        val original = ApplePlaylistControls.capture(before, intact)!!
        var permitted = true
        var time = 0L
        var samples = 0
        var window = 9
        var focus = true
        var offline = true
        var view = missing + buttons
        var breaks = false
        val results = mutableListOf<Pair<String?, String?>>()
        val tasks = ArrayDeque<() -> Unit>()
        val op = ApplePageRefresh(before, 9, { time }, { delay, task ->
            tasks.add { time += delay; task() }
        }, { permitted }, {
            samples++
            if (breaks) error("UI_TREE_CHANGED")
            val emptyView = original.matchesEmptyPlaylist(before, view, favourites, positions)
            if (!emptyView && AppleUiModel.postDispatchFailure(view) == null) {
                require(original.matches(AppleUiModel.parse(view, offline, before), view))
            }
            ApplePageRefresh.Sample(samples, window, view, focus, offline, emptyPlaylist = emptyView)
        }, { "published:$it" }, { error, result -> results.add(error to result) })

        fun tick() = tasks.removeFirst().invoke()
        fun drain() {
            while (tasks.isNotEmpty()) { check(samples < 10); tick() }
        }
    }

    @Test fun sameEmptyHeaderAfterShuffleAllowsOnlyANewPlaylistRead() {
        for (top in listOf(true, false)) with(AfterShuffle(top)) {
            op.start(null, null)
            assertEquals(1, samples)
            assertTrue(results.isEmpty())
            drain()
            assertEquals(2, samples)
            assertEquals("check-only", op.status)
            assertEquals(null to null, results.single())
            assertNull(ApplePlaylistControls.capture(before, view))
        }
    }

    @Test fun aPlaylistThatRedrawsMustSupplyTwoNewIntactViews() = with(AfterShuffle()) {
        op.start(null, before)
        tick()
        view = intact
        tick()
        assertTrue(results.isEmpty())
        drain()
        assertEquals(null to "published:3", results.single())
        assertEquals("published", op.status)
    }

    @Test fun neverAcceptDifferentOrIncompleteEmptyPlaylistProofs() {
        val valid = missing + buttons
        for (bad in listOf(missing, empty + buttons, valid + tracks(1), valid + buttons[2],
            valid.map { if (it.text == "Owner") it.copy(text = "Someone else") else it },
            valid.map { if (it.id == id + "error_page_title") it.copy(text = "Try again") else it },
            valid.map { if (it.id == id + "button_shuffle") it.copy(enabled = false) else it },
            valid.map { if (it.id == id + "button_label") it.copy(text = "Pause") else it },
            valid.map { if (it.id == id + "button_play") it.copy(selected = true) else it },
            valid.map { if (it.id == id + "playback_buttons") it.copy(clickable = false) else it }
        )) with(AfterShuffle()) {
            op.start(null, null)
            view = bad
            drain()
            assertNull(results.single().second)
            assertNotEquals("check-only", op.status)
        }
    }

    @Test fun aDispatchedPlaylistCannotSurviveAChangedLeaseWindowOrFocus() {
        for (change in listOf("expired", "revoked", "other", "obscured", "context", "cancel", "partial")) {
            with(AfterShuffle()) {
                op.start(null, null)
                when (change) {
                    "expired" -> time = 5000
                    "revoked" -> permitted = false
                    "other" -> window++
                    "obscured" -> focus = false
                    "context" -> offline = false
                    "cancel" -> op.cancel()
                    "partial" -> breaks = true
                }
                drain()
                assertNull(change, results.single().second)
                assertNotEquals(change, "check-only", op.status)
            }
        }
    }

    @Test fun unresolvedClickAndDialogCannotGrantPlaylistChecks() {
        with(AfterShuffle()) {
            op.start("UI_TREE_CHANGED", null)
            drain()
            assertEquals(ApplePageRefresh.UNCONFIRMED, results.single().first)
            assertNotEquals("check-only", op.status)
        }
        with(AfterShuffle()) {
            op.start(null, null)
            view = listOf(
                UiNode("0", null, className = "android.widget.FrameLayout"),
                UiNode("0.0", "0", id + "message", "This item is not currently available in your country or region.", className = text),
                UiNode("0.1", "0", text = "OK", className = "android.widget.Button", clickable = true))
            drain()
            assertEquals("APPLE_REGION_NOTICE", results.single().first)
            assertEquals("dialog", op.status)
        }
    }

    @Test fun onlyTheMatchedPlaylistHeaderIssuesBothActions() {
        val proof = ApplePlaylistControls.capture(issued, controls)!!
        assertEquals("$bar.1", proof.play.path)
        assertEquals("$bar.0", proof.shuffle.path)
        assertNull(ApplePlaylistControls.capture(issued, full))
        for (node in buttons) {
            assertNull(ApplePlaylistControls.capture(issued, controls - node))
            assertNull(ApplePlaylistControls.capture(issued, controls - node + node.copy(enabled = false)))
            assertNull(ApplePlaylistControls.capture(issued, controls - node + node.copy(clickable = !node.clickable)))
            assertNull(ApplePlaylistControls.capture(issued, controls + node.copy(path = "0.4.1")))
        }
        val toggle = buttons[1].copy(className = "androidx.cardview.widget.CardView", description = "Shuffle On")
        assertNull(ApplePlaylistControls.capture(issued, controls - buttons[1] + toggle))
        assertNull(ApplePlaylistControls.capture(issued, controls - buttons[1] + buttons[1].copy(parent = "0.4")))
        assertNull(ApplePlaylistControls.capture(issued, controls + UiNode("0.4.0", "0.4", id + "player_controls")))
        assertNull(ApplePlaylistControls.capture(issued, controls + UiNode("0.0.0", "0.0", id + "message")))
        assertNull(ApplePlaylistControls.capture(issued, controls.map {
            if (it.id == id + "top_level_library_page") it.copy(selected = false) else it
        }))
    }

    @Test fun titleOwnerAndFullLiveSongOrderMustRemainBound() {
        val proof = ApplePlaylistControls.capture(issued, controls)!!
        assertFalse(proof.matches(issued, controls.map { if (it.text == "Owner") it.copy(text = "Other") else it }))
        assertFalse(proof.matches(issued, controls.map { if (it.text == "My list") it.copy(text = "Similar") else it }))
        assertFalse(proof.matches(issued, controls.map { if (it.text == "Song 4") it.copy(text = "Other") else it }))
        assertFalse(proof.matches(issued, controls.map {
            if (it.description == "Downloaded Song") it.copy(description = "Download") else it
        }))
        for (v in listOf(issued.copy(playlist = false), issued.copy(hiddenTitle = true), issued.copy(back = null),
            issued.copy(rows = emptyList()), issued.copy(rows = issued.rows.reversed()), issued.copy(previous = list.path),
            issued.copy(rows = issued.rows.map { it.copy(playable = false) }))) {
            assertNull(ApplePlaylistControls.capture(v, controls))
        }
        assertNotNull(ApplePlaylistControls.capture(first, clipped + menu + buttons))
        assertNotNull(ApplePlaylistControls.capture(complete, all + buttons))
        assertNull(ApplePlaylistControls.capture(complete.copy(playlistFooter = null), all + buttons))
        assertNull(ApplePlaylistControls.capture(complete, all.map {
            if (it.text == "7 songs, 31 minutes") it.copy(text = "9 songs, 31 minutes") else it
        } + buttons))
    }

    @Test fun fullSecondViewRequiresTheFirstFiveAndEveryPositionThroughTheFooter() {
        assertTrue(favourites.complete(complete, positions))
        assertFalse(favourites.canCheck(complete))
        assertFalse(favourites.complete(complete, positions - "0.2.2.6"))
        assertFalse(favourites.complete(complete, positions + ("0.2.2.7" to 8)))
        assertFalse(favourites.complete(first, positions))
        for (bad in listOf(complete.copy(playlistFooter = null), complete.copy(hiddenTitle = true),
            complete.copy(previous = null), complete.copy(back = "different"), complete.copy(scroll = list.path),
            complete.copy(playlistFooter = complete.playlistFooter!!.copy(owner = "Other")),
            complete.copy(rows = complete.rows.reversed()), complete.copy(identities = complete.identities.reversed()),
            complete.copy(identities = complete.identities.dropLast(1) + complete.identities.first()),
            complete.copy(rows = complete.rows.dropLast(1) + complete.rows.last().copy(playable = false))))
            assertFalse(favourites.complete(bad, positions))
        assertEquals(ApplePlaylistCheck.INTACT, favourites.inspectPlaylist(complete, all, positions))
        for (s in listOf("Owner", "Song 2", "Song 7", "7 songs, 31 minutes")) {
            val changed = all.map { if (it.text == s) it.copy(text = "Changed") else it }
            assertNull(s, favourites.inspectPlaylist(complete, changed, positions))
        }
    }

    // The source can scroll back to the original top while the phone
    // still holds all seven rows. Only five complete songs are visible.
    private val top = pinned(full)
    private val clipped = top + tracks(6).takeLast(4).filterNot { it.id == id + "subtitle" }
    private val menu = UiNode("0.2.2.6.3", "0.2.2.6", id + "menu_action_button", className = image,
        description = "Song Menu Options", clickable = true)

    @Test fun originalTopOfACompletePlaylistRequiresRestoringTheFullListBeforeUse() {
        for (view in listOf(top, clipped, clipped + menu)) {
            assertEquals(5, AppleUiModel.parse(view, true, complete).rows.size)
            assertEquals(ApplePlaylistCheck.INTACT, favourites.inspectPlaylist(first, view))
            assertEquals(ApplePlaylistCheck.FIRST_PAGE, favourites.inspectPlaylist(complete, view, positions))
            assertNull(favourites.inspectPlaylist(complete, view, positions - "0.2.2.7"))
            assertNull(favourites.inspectPlaylist(complete.copy(playlistFooter = null), view, positions))
            assertNull(favourites.inspectPlaylist(complete.copy(hiddenTitle = true), view, positions))
            assertNull(favourites.inspectPlaylist(complete.copy(rows = complete.rows.reversed()), view, positions))
        }
        // A clipped row does not authorize playing that track or skipping
        // the final comparison of every row, including the hidden ones.
        assertFalse(complete.sameControls(AppleUiModel.parse(clipped, true, complete)))
        assertFalse(favourites.complete(first, positions))
    }

    @Test fun aSimilarPartialPlaylistCannotAuthorizeAScroll() {
        for (label in listOf("Owner", "Song 2", "Song 5", "Song 6", "Artist")) {
            val changed = clipped.map { if (it.text == label) it.copy(text = "Different") else it }
            assertNull(label, favourites.inspectPlaylist(complete, changed, positions))
        }
        for (view in listOf(top.dropLast(1), top - songs.first(), top + tracks(6).takeLast(4),
            top.map { if (it.path == list.path) it.copy(backward = true) else it },
            top.map { if (it.path == list.path) it.copy(forward = false) else it },
            top.map { if (it.path == list.path) it.copy(enabled = false) else it },
            top.map { it.copy(selected = false) },
            top + UiNode("0.4.1", "0.4", id + "player_controls"),
            top + UiNode("0.4.1", "0.4", id + "message"),
            top + UiNode("0.2.2.8", list.path, id + "playlist_footer_container"),
            top + UiNode("0.2.2.1.7", "0.2.2.1", id + "unexpected"),
            clipped.dropLast(1), clipped + menu.copy(description = "Other"),
            clipped + menu.copy(enabled = false), clipped + menu.copy(clickable = false),
            clipped + menu.copy(id = id + "subtitle"), clipped + menu.copy(path = "0.2.2.6.4"),
            clipped.dropLast(1) + clipped.last().copy(description = "Download"),
            clipped.map { if (it.text == "Song 6") it.copy(clickable = true) else it },
            clipped + UiNode("0.2.2.7", list.path, id + "collection_list_item")))
            assertNull(favourites.inspectPlaylist(complete, view, positions))
    }

    @Test fun differentRedrawsCannotCombineIntoAPlaylistReturn() {
        for (a in ApplePlaylistCheck.entries) for (b in ApplePlaylistCheck.entries) {
            val expected = when {
                b == ApplePlaylistCheck.INTACT -> b
                a == b -> a
                else -> null
            }
            assertEquals(expected, a.confirm(b))
        }
    }

    private val searchIcon = UiNode("0.2.0", "0.2", id + "icon_search", className = image, clickable = true)
    private val searchLabel = UiNode("0.2.1", "0.2", id + "dummyView", "Search", "Search", text, clickable = true)
    private val search = (top - songs.last { it.id == id + "subtitle" }).map {
        if (it.path == "0.2") it.copy(forward = true, backward = false) else it
    } + listOf(searchIcon, searchLabel)
    private val offset = clipped.map {
        when (it.path) {
            "0.2" -> it.copy(backward = false)
            list.path -> it.copy(backward = true)
            else -> it
        }
    }

    @Test fun measuredSearchAndOffsetHeadersCanOnlyRequestAScroll() {
        for ((view, expected) in listOf(search to ApplePlaylistCheck.SEARCH_HEADER, offset to ApplePlaylistCheck.OFFSET_HEADER)) {
            val visible = AppleUiModel.parse(view, true, complete)
            assertEquals(if (view === search) 4 else 5, visible.rows.size)
            assertEquals(expected, favourites.inspectPlaylist(complete, view, positions))
            assertNull(favourites.inspectPlaylist(first, view))
            assertFalse(favourites.restored(complete, visible, positions))
            assertNull(favourites.inspectPlaylist(complete, view, emptyMap()))
            assertNull(favourites.inspectPlaylist(complete, view + UiNode("0.4.9", "0.4", id + "queue_main_content"), positions))
            for (node in view.filter { it.path.startsWith("0.2.2.") && it.path > "0.2.2.0.1" }) {
                assertNull(node.path, favourites.inspectPlaylist(complete, view - node, positions))
                assertNull(node.path, favourites.inspectPlaylist(complete,
                    view.map { if (it == node) it.copy(enabled = false) else it }, positions))
                assertNull(node.path, favourites.inspectPlaylist(complete,
                    view.map { if (it == node) it.copy(text = "other") else it }, positions))
            }
        }
        for (node in listOf(searchIcon, searchLabel)) {
            assertNull(favourites.inspectPlaylist(complete, search - node, positions))
            for (changed in listOf(node.copy(id = "different"), node.copy(description = "custom"),
                node.copy(text = "query"), node.copy(clickable = false), node.copy(enabled = false),
                node.copy(className = "android.widget.EditText"), node.copy(selected = true))) {
                assertNull(favourites.inspectPlaylist(complete, search - node + changed, positions))
            }
        }
        assertNull(favourites.inspectPlaylist(complete, search + menu, positions))
        assertNull(favourites.inspectPlaylist(complete, offset + searchLabel, positions))
    }

    @Test fun oneScrollMustReestablishTheEntireShortPlaylist() {
        assertTrue(favourites.restored(complete, complete, positions))
        assertFalse(favourites.restored(complete, complete, positions - "0.2.2.7"))
        for (label in listOf("Owner", "7 songs, 31 minutes", "Song 6", "Song 7", "Artist")) {
            val changed = all.map { if (it.text == label) it.copy(text = "Different") else it }
            assertFalse(favourites.restored(complete, AppleUiModel.parse(changed, true, first), positions))
        }
        for (bad in listOf(complete.copy(fingerprint = "different"), complete.copy(back = null),
            complete.copy(previous = null), complete.copy(hiddenTitle = true), complete.copy(playlistFooter = null),
            complete.copy(rows = complete.rows.dropLast(1) + complete.rows.last().copy(subtitle = "Different"))))
            assertFalse(favourites.restored(complete, bad, positions))
    }

    private val withoutPrevious = all.map { if (it.path == list.path) it.copy(backward = false) else it }

    @Test fun missingPreviousOnlyPermitsDiscardingTheSnapshot() {
        val stale = AppleUiModel.parse(withoutPrevious, true, complete)
        assertEquals(complete.rows, stale.rows)
        assertEquals(complete.playlistFooter, stale.playlistFooter)
        assertNotEquals(complete.fingerprint, stale.fingerprint)
        assertNull(stale.previous)
        assertFalse(complete.sameControls(stale))
        assertNull(favourites.inspectPlaylist(complete, withoutPrevious, positions))
        assertTrue(ApplePlaylistCheck.missingPrevious(complete, withoutPrevious))
        for (sample in listOf(top, all, search, offset, missing, withoutPrevious - withoutPrevious.last(),
            withoutPrevious + UiNode("0.4.2", "0.4", id + "message"),
            withoutPrevious.map { if (it.path == list.path) it.copy(forward = true) else it },
            withoutPrevious.map { if (it.path == list.path) it.copy(enabled = false) else it },
            withoutPrevious.map { if (it.path.endsWith(".7.2")) it.copy(enabled = false) else it },
            withoutPrevious.map { if (it.id == id + "top_level_library_page") it.copy(selected = false) else it })) {
            assertFalse(ApplePlaylistCheck.missingPrevious(complete, sample))
        }
        for (target in listOf("Owner", "Song 1", "Song 7", "Artist", "7 songs, 31 minutes")) {
            assertFalse(ApplePlaylistCheck.missingPrevious(complete, withoutPrevious.map {
                if (it.text == target) it.copy(text = "Changed") else it
            }))
        }
        assertFalse(ApplePlaylistCheck.missingPrevious(first, withoutPrevious))
    }

    @Test fun onlyTheSameEmptyShellCanWaitForTheFirstSample() {
        val noRows = missing.dropLast(3)
        val shell = missing.dropLast(2)
        fun waits(nodes: List<UiNode>, positions: Map<String, Int> = this.positions): Boolean {
            var loading = false
            assertNull(favourites.inspectPlaylist(complete, nodes, positions) { loading = true })
            return loading
        }
        assertTrue(waits(noRows))
        assertTrue(waits(shell))
        assertFalse(waits(shell, emptyMap()))
        assertFalse(waits(missing.dropLast(1)))
        assertFalse(waits(shell + UiNode("0.4.1", "0.4", id + "message")))
        assertFalse(waits(shell + UiNode("0.2.2.1.0", "0.2.2.1", id + "title")))
        assertFalse(waits(shell.dropLast(1) + shell.last().copy(clickable = true)))
        assertFalse(waits(noRows.map { if (it.text == "Owner") it.copy(text = "Other") else it }))
        assertFalse(waits(noRows.map { if (it.path == list.path) it.copy(backward = true) else it }))
        assertFalse(waits(noRows.map { if (it.id == id + "collection_header_title") it.copy(text = "Other") else it }))
        assertFalse(waits(noRows.filterNot { it.id == id + "top_level_library_page" }))
    }

    @Test fun onlyNewMatchingViewsCanAuthorizeNavigationAfterTheGap() {
        for (a in ApplePlaylistCheck.entries) for (b in ApplePlaylistCheck.entries) {
            val read = ApplePlaylistRead(true)
            assertEquals(ApplePlaylistRead.Step.WAIT, read.observe(null, true))
            if (a == ApplePlaylistCheck.INTACT) {
                assertEquals(ApplePlaylistRead.Step.ACCEPT, read.observe(a, false))
            } else {
                assertEquals(ApplePlaylistRead.Step.CONFIRM, read.observe(a, false))
                val same = b == a || b == ApplePlaylistCheck.INTACT
                assertEquals(if (same) ApplePlaylistRead.Step.ACCEPT else ApplePlaylistRead.Step.REJECT,
                    read.observe(b, false))
            }
            assertEquals(ApplePlaylistRead.Step.REJECT, read.observe(b, false))
        }
    }

    @Test fun noSecondWaitOrLateGapOrUnknownLayout() {
        val reject = ApplePlaylistRead.Step.REJECT
        val empty = ApplePlaylistCheck.EMPTY
        assertEquals(reject, ApplePlaylistRead(false).observe(null, true))
        assertEquals(reject, ApplePlaylistRead(true).observe(null, false))
        assertEquals(reject, ApplePlaylistRead(true).observe(empty, true))
        for (gap in listOf(true, false)) {
            val read = ApplePlaylistRead(true)
            if (gap) assertEquals(ApplePlaylistRead.Step.WAIT, read.observe(null, true))
            else assertEquals(ApplePlaylistRead.Step.CONFIRM, read.observe(empty, false))
            assertEquals(reject, read.observe(null, true))
            assertEquals(reject, read.observe(empty, false))
        }
    }

    @Test fun rejectedLayoutRecordsOnlyStagesAndCounts() {
        val different = all.map { if (it.text == "Song 1") it.copy(text = "Private") else it }
        for ((view, reason) in listOf(
            different to "rows-7-7-7",
            (missing - missing.last()) to "message",
            all.filterNot { it.id == id + "collection_header_title" } to "header",
            all.filterNot { it.id == id + "collection_header_artist" } to "owner",
            all.filterNot { it.id == id + "recycler_view" } to "container",
            all.filterNot { it.id == id + "top_level_library_page" } to "tab",
            all.filterNot { it.description == "Navigate up." } to "back",
            (all + UiNode("0.4.1", "0.4", id + "player_controls")) to "surface"
        )) {
            assertNull(favourites.inspectPlaylist(complete, view, positions))
            assertEquals(reason, ApplePlaylistCheck.rejectedLayout(complete, view))
        }
    }

    @Test fun emptyMessageIsSpecificToTheOriginalPinnedFolder() {
        assertEquals(ApplePlaylistCheck.EMPTY, favourites.inspectPlaylist(first, missing))
        assertEquals(ApplePlaylistCheck.EMPTY, favourites.inspectPlaylist(complete, missing, positions))
        assertNull(favourites.inspectPlaylist(complete, missing))
        assertNull(favourites.inspectPlaylist(first, pinned(empty)))
        assertNull(child.inspectPlaylist(issued, missing))
        assertNull(AppleSectionReturn.Child(0, first, "Owner", (1..5).toList()).inspectPlaylist(first, missing))
        assertNull(AppleSectionReturn.Child(1, first, "Owner", (1..5).toList(), true).inspectPlaylist(first, missing))
        for (node in missing) assertNull(node.path, favourites.inspectPlaylist(complete, missing - node, positions))
    }

    @Test fun aTornReadCanBeReplacedOnceButACorrectlyReadChangeIsFinal() {
        for ((sample, expected) in listOf(all to ApplePlaylistCheck.INTACT, missing to ApplePlaylistCheck.EMPTY,
            (missing - missing.last()) to null, (all + UiNode("0.4.3", "0.4", id + "message")) to null)) {
            var reads = 0
            var discarded = 0
            val verdict = ApplePageRead.playlist({ true }, { discarded++ }) {
                if (++reads == 1) error("UI_TREE_CHANGED")
                favourites.inspectPlaylist(complete, sample, positions)
            }
            assertEquals(expected, verdict)
            assertEquals(2, reads)
            assertEquals(1, discarded)
        }
        var reads = 0
        assertNull(ApplePageRead.playlist({ true }, { fail() }) {
            reads++
            favourites.inspectPlaylist(complete, all.dropLast(1), positions)
        })
        assertEquals(1, reads)
    }

    @Test fun aPlaylistReadCannotOutliveItsWindowOrRetryAnythingElse() {
        for (cut in 0..3) {
            var current = cut != 0
            var reads = 0
            var discarded = 0
            val verdict = runCatching {
                ApplePageRead.playlist({ current }, {
                    discarded++
                    if (cut == 2) current = false
                }) {
                    if (++reads == 1) {
                        if (cut == 1) current = false
                        error("UI_TREE_CHANGED")
                    }
                    current = false
                    ApplePlaylistCheck.EMPTY
                }
            }
            assertNull(verdict.getOrNull())
            assertEquals(if (cut == 1) "UI_TREE_CHANGED" else null, verdict.exceptionOrNull()?.message)
            assertEquals(listOf(0, 1, 1, 2)[cut], reads)
            assertEquals(if (cut >= 2) 1 else 0, discarded)
        }
        for (code in listOf("UI_TREE_CHANGED", "UI_UNEXPECTED_SCREEN", "STALE_LIBRARY", "UI_ACTION_FAILED")) {
            var reads = 0
            var discarded = 0
            val result = runCatching {
                ApplePageRead.playlist<ApplePlaylistCheck>({ true }, { discarded++ }) {
                    reads++
                    if (code == "UI_UNEXPECTED_SCREEN") throw IllegalArgumentException(code)
                    error(code)
                }
            }
            assertEquals(code, result.exceptionOrNull()?.message)
            assertEquals(if (code == "UI_TREE_CHANGED") 2 else 1, reads)
            assertEquals(reads - 1, discarded)
        }
    }

    @Test fun partialConflictingOrActionableErrorsCannotLeadToNavigation() {
        for (extra in listOf("error_page_title", "error_page_description", "message", "player_controls",
            "collection_list_item", "playlist_footer_container", "track_action_button", "new_playlist_add_music_container"))
            assertNull(extra, favourites.inspectPlaylist(complete, missing + UiNode("0.4.1", "0.4", id + extra), positions))
        for (node in missing.takeLast(3)) {
            for (edit in listOf(node.copy(text = "Other"), node.copy(description = "Other"),
                node.copy(clickable = true), node.copy(enabled = false), node.copy(parent = "elsewhere"),
                node.copy(path = node.path + ".1"), node.copy(className = "android.view.View"))) {
                assertNull(node.path, favourites.inspectPlaylist(complete, missing - node + edit, positions))
            }
        }
        for (change in listOf<(UiNode) -> UiNode>(
            { if (it.text == "Owner") it.copy(text = "Other") else it },
            { it.copy(selected = false) }, { it.copy(forward = false) }, { it.copy(backward = true) }))
            assertNull(favourites.inspectPlaylist(complete, missing.map(change), positions))
    }

    @Test fun evidenceOnlyForTheSameFullyIdentifiedPlaylist() {
        assertEquals(5, issued.rows.size)
        assertTrue(child.canCheck(issued))
        assertEquals(ApplePlaylistCheck.INTACT, child.inspectPlaylist(issued, full))
        assertEquals(ApplePlaylistCheck.EMPTY, child.inspectPlaylist(issued, empty))
        assertTrue(AppleUiModel.parse(empty, true, issued).rows.isEmpty())
        assertNull(child.inspectPlaylist(issued, header + list))
        assertNull(child.inspectPlaylist(issued, empty + songs.last()))
        for (node in empty) assertNull(node.path, child.inspectPlaylist(issued, empty - node))
    }

    @Test fun changedOrObscuredListsNeverAuthorizeNavigation() {
        for (nodes in listOf(full, empty)) {
            for (other in listOf("message", "player_controls", "queue_main_content", "collection_header_artist",
                "lyrics", "library_details_list", "main_title", "toolbar_title"))
                assertNull(other, child.inspectPlaylist(issued, nodes + UiNode("0.4.0", "0.4", id + other)))
            for (change in listOf<(UiNode) -> UiNode>(
                { if (it.text == "My list" || it.text == "Owner") it.copy(text = "Other") else it },
                { if (it.text == "Owner") it.copy(text = "Someone else") else it },
                { it.copy(selected = false) }, { if (it.path == list.path) it.copy(backward = true) else it }
            )) assertNull(child.inspectPlaylist(issued, nodes.map(change)))
        }
        assertNull(child.inspectPlaylist(issued, full.map { if (it.text == "Song 3") it.copy(text = "Other") else it }))
        assertNull(child.inspectPlaylist(issued, full - songs.last()))
        assertNull(child.inspectPlaylist(issued, empty + UiNode("0.2.2.2", list.path)))
        assertNull(child.inspectPlaylist(issued, empty.dropLast(1) + empty.last().copy(text = "Play")))
    }

    private val scrolled = AppleUiModel.parse(header.dropLast(3) + list.copy(forward = true, backward = true) +
        songs.map { node ->
            if (node.text.startsWith("Song ")) node.copy(text = "Song " + (node.text.last().digitToInt() + 4))
            else node
        }, true, issued)

    private fun returning() = ApplePlaylistReturn.start(true, "previous", 1, 0,
        "UI_UNEXPECTED_SCREEN", child, scrolled)!!

    @Test fun firstTapAfterLoadingAheadRequiresTwoMatchingSamplesOfTheOriginalTop() {
        assertTrue(scrolled.hiddenTitle)
        assertEquals(issued.identities.last(), scrolled.identities.first())
        val loading = header.dropLast(3) + list
        for (top in listOf(empty, full)) {
            for (gap in listOf(true, false)) {
                val check = returning()
                if (gap) assertEquals(ApplePlaylistReturn.Step.READ, check.observe(loading))
                assertEquals(ApplePlaylistReturn.Step.READ, check.observe(top))
                assertEquals(ApplePlaylistReturn.Step.REOPEN, check.observe(top))
                assertEquals(top == empty, check.empty)
                assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(top))
            }
        }
        val check = returning()
        assertEquals(ApplePlaylistReturn.Step.READ, check.observe(loading))
        assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(loading))
        assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(empty))
    }

    @Test fun noChangeOfPageOwnerStateOrOverlayDuringRecovery() {
        val loading = header.dropLast(3) + list
        val dialog = UiNode("0.0.1", "0.0", id + "message")
        for (bad in listOf(empty + dialog, loading + dialog, full + dialog,
            full.map { if (it.text == "Song 3") it.copy(text = "Other") else it },
            empty.map { if (it.text == "Owner") it.copy(text = "Changed") else it },
            empty.map { if (it.text == "My list") it.copy(text = "Other") else it },
            full.map { it.copy(selected = false) }, header + list, loading - list, loading + songs)) {
            assertEquals(ApplePlaylistReturn.Step.REJECT, returning().observe(bad))
            val check = returning()
            assertEquals(ApplePlaylistReturn.Step.READ, check.observe(empty))
            assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(bad))
            assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(empty))
        }
        val check = returning()
        assertEquals(ApplePlaylistReturn.Step.READ, check.observe(empty))
        assertEquals(ApplePlaylistReturn.Step.REJECT, check.observe(full))
    }

    @Test fun onlyAnUndispatchedBackwardReadFromAnOverlappingPlaylistOnWake() {
        fun start(waking: Boolean = true, kind: String? = "previous", page: Int = 1, requested: Int = 0,
                  error: String? = "STALE_LIBRARY", proof: AppleSectionReturn.Child? = child) =
            ApplePlaylistReturn.start(waking, kind, page, requested, error, proof, scrolled)
        assertNotNull(start())
        assertNull(start(waking = false))
        assertNull(start(proof = null))
        for (kind in listOf("play", "scroll", "browse", "back", null)) assertNull(start(kind = kind))
        for (page in listOf(0, 2, 3)) assertNull(start(page = page))
        for (page in listOf(1, 2, 3)) assertNull(start(requested = page))
        for (reason in listOf("UI_FOREGROUND_REQUIRED", "UI_ACTION_FAILED", "UI_ACTION_TIMEOUT",
            "UI_TREE_CHANGED", "UI_PLAYER_COVERED", "AUTHORIZATION_DENIED", "EXPIRED_ITEM", null))
            assertNull(start(error = reason))
        for (bad in listOf(issued, scrolled.copy(hiddenTitle = false), scrolled.copy(playlist = false),
            scrolled.copy(title = "Other"), scrolled.copy(back = null), scrolled.copy(previous = "elsewhere"),
            scrolled.copy(scroll = null), scrolled.copy(layer = "0.1"), scrolled.copy(downloadedRoot = true),
            scrolled.copy(identities = scrolled.identities.reversed()), scrolled.copy(identities = emptyList()),
            scrolled.copy(identities = scrolled.identities.dropLast(1) + issued.identities.first()),
            scrolled.copy(identities = scrolled.identities.dropLast(1) + scrolled.identities.first()),
            scrolled.copy(rows = scrolled.rows.map { it.copy(playable = false) })))
            assertFalse(child.canReturnFrom(bad))
    }

    @Test fun noGuessingAtOldPageOrSequence() {
        for (other in listOf(issued.copy(previous = list.path), issued.copy(back = null), issued.copy(playlist = false),
            issued.copy(rows = issued.rows.reversed()), issued.copy(fingerprint = "different"), issued.copy(hiddenTitle = true)))
            assertFalse(child.canCheck(other))
        assertFalse(AppleSectionReturn.Child(1, issued, "Owner", (0..4).toList()).canCheck(issued))
    }
}
