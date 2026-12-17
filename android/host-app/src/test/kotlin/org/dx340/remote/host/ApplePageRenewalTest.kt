package org.dx340.remote.host

import org.dx340.remote.host.ApplePageRenewal.Decision
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiRow
import org.junit.Assert.assertEquals
import org.junit.Test

class ApplePageRenewalTest {
    private val album = ParsedAppleUi(
        "Record", listOf(
            UiRow("0.1.1", "First", playable = true, browsable = false),
            UiRow("0.1.2", "Second", playable = true, browsable = false)
        ), "back", "0.1", false, "original", listOf("full first", "full second"),
        collectionSize = 12, layer = "0.1", trackNumbers = listOf("1", "2")
    )
    private val moved = album.copy(
        rows = album.rows.mapIndexed { i, row -> row.copy(path = "0.2.${i + 2}") },
        layer = "0.2", scroll = "0.2", fingerprint = "moved", trackNumbers = listOf("1", null)
    )
    private val proof = ApplePageRenewal(album, 9, 4200)

    @Test fun stablePostClickSamplesRetainTheTwoReadFastPath() {
        assertEquals(Decision.READ_AGAIN, proof.observe(null, album, 9, true, 200))
        assertEquals(Decision.PUBLISH, proof.observe(album, album, 9, true, 500))
        assertEquals(0, proof.redraws)
    }

    @Test fun redrawWhileMarkingTrackTwoNeedsAnotherIndependentRead() {
        assertEquals(Decision.READ_AGAIN, proof.observe(album, moved, 9, true, 200))
        assertEquals(1, proof.redraws)
        assertEquals(Decision.PUBLISH, proof.observe(moved, moved.copy(fingerprint = "animation"), 9, true, 500))
    }

    @Test fun unstableControlsCannotKeepTheRequestAlive() {
        assertEquals(Decision.READ_AGAIN, proof.observe(album, moved, 9, true, 200))
        assertEquals(Decision.READ_AGAIN, proof.observe(moved, album, 9, true, 500))
        assertEquals(Decision.UNSTABLE, proof.observe(album, moved, 9, true, 800))
        assertEquals(2, proof.redraws)
    }

    @Test fun redrawNeverExtendsDeadlineOrAuthority() {
        assertEquals(Decision.READ_AGAIN, proof.observe(album, moved, 9, true, 4100))
        assertEquals(Decision.EXPIRED, proof.observe(moved, moved, 9, true, 4400))
        assertEquals(Decision.LOST, ApplePageRenewal(album, 9, 4200).observe(moved, moved, 9, false, 800))
        assertEquals(Decision.WINDOW_CHANGED, ApplePageRenewal(album, 9, 4200).observe(moved, moved, 8, true, 800))
    }

    @Test fun changedControlsFailEvenAfterAnAllowedRedraw() {
        val changes = mapOf(
            moved.copy(title = "Other") to Decision.TITLE_CHANGED,
            moved.copy(identities = listOf("full first", "new second")) to Decision.LABELS_CHANGED,
            moved.copy(collectionSize = 13) to Decision.ACTIONS_CHANGED,
            moved.copy(rows = moved.rows.reversed()) to Decision.ACTIONS_CHANGED,
            moved.copy(rows = moved.rows.map { it.copy(playable = false) }) to Decision.ACTIONS_CHANGED,
            moved.copy(trackNumbers = listOf("1", "3")) to Decision.ACTIONS_CHANGED,
            moved.copy(previous = "backwards") to Decision.ACTIONS_CHANGED,
            moved.copy(back = null) to Decision.ACTIONS_CHANGED,
            moved.copy(playlist = true) to Decision.ACTIONS_CHANGED
        )
        for ((changed, expected) in changes) {
            val attempt = ApplePageRenewal(album, 9, 4200)
            assertEquals(Decision.READ_AGAIN, attempt.observe(album, moved, 9, true, 200))
            assertEquals(expected, attempt.observe(moved, changed, 9, true, 500))
        }
    }

    @Test fun interruptedReadDiscardsTheFirstSample() {
        assertEquals(Decision.READ_AGAIN, proof.observe(album, moved, 9, true, 200))
        assertEquals(Decision.READ_AGAIN, proof.observe(null, moved, 9, true, 650))
        assertEquals(Decision.PUBLISH, proof.observe(moved, moved, 9, true, 950))
    }

    @Test fun noRecoveryAcrossTwoDifferentVisibleNumbersOrOppositeShifts() {
        val hidden = album.copy(trackNumbers = listOf("1", null))
        val wrongNumber = moved.copy(trackNumbers = listOf("1", "3"))
        assertEquals(Decision.UNSTABLE, ApplePageRenewal(hidden, 9, 4200)
            .observe(album, wrongNumber, 9, true, 200))
        val backwards = album.copy(rows = album.rows.mapIndexed { i, row -> row.copy(path = "0.1.$i") })
        assertEquals(Decision.UNSTABLE, proof.observe(backwards, moved, 9, true, 200))
    }

    @Test fun animatedLayerSwapWithoutSiblingMovementNeedsNoExtraRead() {
        val layer = album.copy(rows = album.rows.mapIndexed { i, row -> row.copy(path = "0.2.${i + 1}") },
            layer = "0.2", scroll = "0.2", trackNumbers = listOf("1", null))
        assertEquals(Decision.PUBLISH, proof.observe(album, layer, 9, true, 200))
        assertEquals(0, proof.redraws)
    }

    @Test fun finalReadCanReplaceAnAnimationButCannotPublishIt() {
        val paused = album.copy(visibleAlbumFingerprint = "album artist and numbered controls")
        val transition = moved.copy(visibleAlbumFingerprint = "moving")
        val playing = paused.copy(layer = "0.3", scroll = "0.3", trackNumbers = listOf("1", null),
            rows = album.rows.mapIndexed { i, row -> row.copy(path = "0.3.${i + 1}") })
        val fresh = ApplePageRenewal(paused, 9, 4200)
        assertEquals(Decision.READ_AGAIN, fresh.observe(transition, playing, 9, true, 350))
        assertEquals("123", fresh.layout)
        assertEquals(Decision.PUBLISH, fresh.observe(playing, playing, 9, true, 650))
        assertEquals("133", fresh.layout)
        assertEquals(1, fresh.redraws)
    }

    @Test fun aChangedArtistOrVisibleNumberCannotRenewAfterPause() {
        val paused = album.copy(visibleAlbumFingerprint = "album artist and numbered controls")
        val other = paused.copy(layer = "0.3", scroll = "0.3", trackNumbers = listOf("1", null),
            rows = album.rows.mapIndexed { i, row -> row.copy(path = "0.3.${i + 1}") })
        val changed = listOf(other.copy(visibleAlbumFingerprint = "different"),
            other.copy(trackNumbers = listOf("4", null)), other.copy(back = null))
        for (next in changed) {
            val fresh = ApplePageRenewal(paused, 9, 4200)
            assertEquals(Decision.ACTIONS_CHANGED, fresh.observe(other, next, 9, true, 300))
            assertEquals(0, fresh.redraws)
        }
    }
}
