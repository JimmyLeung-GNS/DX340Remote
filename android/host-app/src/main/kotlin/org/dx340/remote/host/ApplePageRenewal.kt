package org.dx340.remote.host

import org.dx340.remote.sources.ParsedAppleUi

/** Read-only, single-use proof for issuing fresh IDs after one Apple Music click.
 * A numbered album can move as the playback glyph appears. A moved sample is
 * never enough by itself. The new layout must be observed twice in succession. */
internal class ApplePageRenewal(
    private val original: ParsedAppleUi,
    private val window: Int,
    private val deadline: Long
) {
    enum class Decision(val status: String) {
        READ_AGAIN("settling"), PUBLISH("matched"),
        WINDOW_CHANGED("window-changed"), LOST("authority-changed"), EXPIRED("expired"),
        TITLE_CHANGED("title-changed"), LABELS_CHANGED("labels-changed"),
        ACTIONS_CHANGED("actions-changed"), UNSTABLE("redraw")
    }

    var redraws = 0
        private set

    fun observe(previous: ParsedAppleUi?, next: ParsedAppleUi, currentWindow: Int,
                allowed: Boolean, now: Long): Decision {
        if (window != currentWindow) return Decision.WINDOW_CHANGED
        if (!allowed) return Decision.LOST
        if (now > deadline) return Decision.EXPIRED
        if (original.title != next.title) return Decision.TITLE_CHANGED
        if (original.identities != next.identities) return Decision.LABELS_CHANGED
        if (!original.canRenew(next)) return Decision.ACTIONS_CHANGED
        if (previous == null) return Decision.READ_AGAIN
        if (!original.canRenew(previous)) return Decision.ACTIONS_CHANGED
        if (previous.samePage(next) || previous.sameControls(next)) return Decision.PUBLISH

        // Both samples individually matched the original album, but their
        // controls moved. Only accept a uniform shift of unambiguous tracks.
        // Never wait through a real change of labels, numbering or actions.
        if (original.playlist || original.collectionSize == null || original.rows.size < 2 ||
            original.identities.distinct().size != original.rows.size ||
            original.rows.any { !it.playable || it.browsable } ||
            !previous.canRenew(next) || redraws >= 2) return Decision.UNSTABLE
        redraws++
        return Decision.READ_AGAIN
    }
}
