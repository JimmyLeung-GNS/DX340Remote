package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test
import org.dx340.remote.sources.AppleRootNavigation.Action
import org.dx340.remote.sources.AppleRootNavigation.Decision

class AppleRootNavigationTest {
    private val back = UiNode("0.2", "0", className = "android.view.View", clickable = true)
    private val album = page("Album")
    private fun AppleRootNavigation.sample(at: Long, window: Int = 41, action: Action = Action.BACK,
        node: UiNode = back, origin: ParsedAppleUi? = album, focused: Boolean = true) =
        ready(window, action, node, origin, focused, at)

    @Test fun pausedAlbumMustRegainFocusAndKeepTheSameControl() {
        val nav = AppleRootNavigation()
        assertFalse(nav.sample(0, focused = false))
        assertFalse(nav.sample(500))
        assertFalse(nav.sample(670))
        assertTrue(nav.sample(680))
        assertFalse(nav.sample(690, focused = false))
        assertFalse(nav.sample(990))
        assertTrue(nav.sample(1250))
    }
    @Test fun changesInWindowPathActionOrPageRestartTheCheck() {
        val nav = AppleRootNavigation()
        assertFalse(nav.sample(0))
        assertFalse(nav.sample(250, window = 43))
        assertFalse(nav.sample(500, window = 43, node = back.copy(path = "0.3")))
        assertFalse(nav.sample(750, window = 43, node = back.copy(path = "0.3"), action = Action.LIBRARY))
        assertFalse(nav.sample(1000, window = 43, node = back.copy(path = "0.3"), action = Action.LIBRARY, origin = null))
        assertTrue(nav.sample(1250, window = 43, node = back.copy(path = "0.3"), action = Action.LIBRARY, origin = null))
    }
    @Test fun incompleteControlAndClockRegressionCannotAuthorizeNavigation() {
        val nav = AppleRootNavigation()
        assertFalse(nav.sample(0))
        assertFalse(nav.sample(250, node = back.copy(enabled = false)))
        assertFalse(nav.sample(500, node = back.copy(clickable = false)))
        assertFalse(nav.sample(750))
        assertFalse(nav.sample(500))
        assertFalse(nav.sample(660))
        assertTrue(nav.sample(700))
    }
    @Test fun staleBeforeDispatchAllowsFreshLookupButNotADuplicateClick() {
        val nav = AppleRootNavigation()
        assertFalse(nav.sample(0))
        assertTrue(nav.sample(250))
        nav.resetSample() // the live toolbar disappeared before performAction
        assertEquals(Decision.NAVIGATE, nav.observe(album, false, 500))
        assertFalse(nav.sample(500))
        assertTrue(nav.sample(750))
        nav.started(Action.BACK, album)
        nav.resetSample() // a false return or missing frame cannot undo dispatch
        assertEquals(Decision.WAIT, nav.observe(album, false, 1000))
        assertFalse(nav.sample(1000))
        assertFalse(nav.sample(1300))
        assertThrows(IllegalStateException::class.java) { nav.started(Action.BACK, album) }
    }
    @Test fun verifiedParentDoesNotNeedAnotherDelayUnlessFocusWasLost() {
        val nav = AppleRootNavigation()
        nav.started(Action.BACK, album)
        val albums = page("Albums")
        assertEquals(Decision.WAIT, nav.observe(albums, false, 300))
        assertEquals(Decision.NAVIGATE, nav.observe(albums, false, 750))
        assertTrue(nav.sample(750, origin = albums))
        assertFalse(nav.sample(800, origin = albums, focused = false))
        assertFalse(nav.sample(1100, origin = albums))
        assertTrue(nav.sample(1300, origin = albums))
    }
    @Test fun downloadedRootNeverArmsNavigationWhileWaitingToPublish() {
        val nav = AppleRootNavigation()
        assertTrue(nav.canSeekLibraryTop)
        val root = page("Downloaded", root = true)
        assertEquals(Decision.WAIT, nav.observe(root, false, 0))
        assertFalse(nav.canSeekLibraryTop)
        assertFalse(nav.sample(250, origin = root))
        assertFalse(nav.sample(500, origin = root))
        assertEquals(Decision.PUBLISH, nav.observe(root, false, 650))
    }
    @Test fun mainGridCompletesJustTheTabTransitionAndStillChecksDownloads() {
        val nav = AppleRootNavigation()
        nav.started(Action.LIBRARY, null)
        assertEquals(Decision.WAIT, nav.observe(null, false, 100))
        nav.reachedLibraryGrid()
        assertEquals(Decision.NAVIGATE, nav.observe(null, true, 1500))
        assertFalse(nav.sample(1500, action = Action.DOWNLOADS, origin = null))
        assertTrue(nav.sample(1700, action = Action.DOWNLOADS, origin = null))
        nav.started(Action.DOWNLOADS, null)
        val root = page("Downloaded", root = true)
        assertEquals(Decision.WAIT, nav.observe(root, false, 1900))
        assertFalse(nav.canSeekLibraryTop)
        assertEquals(Decision.PUBLISH, nav.observe(root, false, 2350))
    }
    @Test fun gridCannotCancelAPendingBackOrDownloadsOrASeenRoot() {
        for (action in listOf(Action.BACK, Action.DOWNLOADS)) {
            val nav = AppleRootNavigation()
            nav.started(action, album)
            assertThrows(IllegalStateException::class.java) { nav.reachedLibraryGrid() }
            assertEquals(Decision.WAIT, nav.observe(album, false, 1000))
        }
        val nav = AppleRootNavigation()
        nav.observe(page("Downloaded", root = true), false, 0)
        assertThrows(IllegalStateException::class.java) { nav.reachedLibraryGrid() }
    }
    @Test fun scrollingCannotBypassAPendingClick() {
        for (action in Action.entries) {
            val nav = AppleRootNavigation()
            nav.started(action, null)
            assertEquals(action == Action.LIBRARY, nav.canSeekLibraryTop)
            assertEquals(Decision.WAIT, nav.observe(null, false, 1000))
            assertEquals(action == Action.LIBRARY, nav.canSeekLibraryTop)
        }
    }

    private fun page(title: String, row: String = "Track", path: String = "0.2", root: Boolean = false) =
        ParsedAppleUi(title, listOf(UiRow(path, row, "", !root, root)), "0.1", null, root, path)
    @Test fun downloadsIsNotClickedAgainWhileOriginOrUnknownFrameRemains() {
        val nav = AppleRootNavigation(); nav.started(Action.DOWNLOADS, null)
        assertEquals(Decision.WAIT, nav.observe(null, true, 0))
        assertEquals(Decision.WAIT, nav.observe(null, false, 1000))
    }
    @Test fun rootMustBeVerifiedAndStableBeforePublishing() {
        val nav = AppleRootNavigation(); val root = page("Downloaded", root = true)
        nav.started(Action.DOWNLOADS, null)
        assertEquals(Decision.WAIT, nav.observe(root, false, 0))
        assertEquals(Decision.WAIT, nav.observe(root, false, 449))
        assertEquals(Decision.PUBLISH, nav.observe(root, false, 450))
    }
    @Test fun backDoesNotRepeatForToolbarOrRowPathMovement() {
        val nav = AppleRootNavigation(); nav.started(Action.BACK, page("Songs"))
        assertEquals(Decision.WAIT, nav.observe(page("Songs", path = "0.3"), false, 1000))
    }
    @Test fun nextBackWaitsForStableParentContext() {
        val nav = AppleRootNavigation(); nav.started(Action.BACK, page("Album"))
        assertEquals(Decision.WAIT, nav.observe(page("Albums"), false, 0))
        assertEquals(Decision.NAVIGATE, nav.observe(page("Albums"), false, 450))
        nav.started(Action.BACK, page("Albums"))
        assertEquals(Decision.WAIT, nav.observe(null, true, 500))
        assertEquals(Decision.NAVIGATE, nav.observe(null, true, 950))
    }
    @Test fun changingCandidateResetsItsSettlingInterval() {
        val nav = AppleRootNavigation(); nav.started(Action.BACK, page("Album"))
        assertEquals(Decision.WAIT, nav.observe(page("Albums", row = "A"), false, 0))
        assertEquals(Decision.WAIT, nav.observe(page("Albums", row = "B"), false, 400))
        assertEquals(Decision.WAIT, nav.observe(page("Albums", row = "B"), false, 500))
        assertEquals(Decision.NAVIGATE, nav.observe(page("Albums", row = "B"), false, 850))
    }
    @Test fun libraryWaitsForAnIdentifiedDestination() {
        val nav = AppleRootNavigation(); nav.started(Action.LIBRARY, null)
        assertEquals(Decision.WAIT, nav.observe(null, false, 0))
        assertEquals(Decision.WAIT, nav.observe(null, true, 500))
        assertEquals(Decision.NAVIGATE, nav.observe(null, true, 950))
        nav.started(Action.LIBRARY, page("Songs"))
        assertEquals(Decision.WAIT, nav.observe(page("Songs"), false, 2000))
    }
    @Test fun unknownFramesCannotCompleteAnUnknownBack() {
        val nav = AppleRootNavigation(); nav.started(Action.BACK, null)
        assertEquals(Decision.WAIT, nav.observe(null, false, 500))
        assertEquals(Decision.WAIT, nav.observe(page("Albums"), false, 1000))
        assertEquals(Decision.NAVIGATE, nav.observe(page("Albums"), false, 1450))
    }
    @Test fun newRequestHasNoPendingActionAndClockRegressionDoesNotPublish() {
        val nav = AppleRootNavigation(); assertEquals(Decision.NAVIGATE, nav.observe(null, false, 0))
        val root = page("Downloaded", root = true)
        assertEquals(Decision.WAIT, nav.observe(root, false, 1000))
        assertEquals(Decision.WAIT, nav.observe(root, false, 900))
        assertEquals(Decision.WAIT, nav.observe(root, false, 1300))
        assertEquals(Decision.PUBLISH, nav.observe(root, false, 1350))
    }
    @Test fun losingRootDuringSettlingDoesNotNavigateAway() {
        val nav = AppleRootNavigation(); val root = page("Downloaded", root = true)
        assertEquals(Decision.WAIT, nav.observe(root, false, 0))
        assertEquals(Decision.WAIT, nav.observe(null, false, 250))
        assertEquals(Decision.WAIT, nav.observe(root, false, 500))
        assertEquals(Decision.PUBLISH, nav.observe(root, false, 950))
    }
}
