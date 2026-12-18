package org.dx340.remote.protocol

data class BrowseContext(val source: String, val epoch: String, val mode: String, val assistedReady: Boolean)
enum class BrowseReset { NONE, ALL, ASSISTED }
data class BrowseInvalidation(val reset: BrowseReset, val message: String?)

/** Presentation invalidation only. Never dispatches a request or retries playback. */
object BrowseContextTransition {
    // STATE_CHANGED can overtake its page or arrive after a newer one.
    // Only the matching Apple revision can lose its controls.
    fun covered(source: String?, epoch: String?, pageSource: String?, pageEpoch: String?,
                revision: String?, covered: String?, assisted: Boolean): Boolean =
        assisted && source == "com.apple.android.music" && source == pageSource &&
            !epoch.isNullOrEmpty() && epoch == pageEpoch && !revision.isNullOrEmpty() && revision == covered

    fun evaluate(old: BrowseContext, new: BrowseContext, hasLibrary: Boolean, hasQueue: Boolean,
                 assistedLibrary: Boolean, notify: Boolean): BrowseInvalidation = when {
        old.source != new.source || old.epoch != new.epoch || old.mode != new.mode -> BrowseInvalidation(
            BrowseReset.ALL, if (notify && (hasLibrary || hasQueue)) "Library changed. Browse again or refresh Queue." else null)
        old.assistedReady != new.assistedReady && assistedLibrary -> BrowseInvalidation(
            BrowseReset.ASSISTED, when {
                !notify || !hasLibrary -> null
                new.assistedReady -> "Tap Library to load a fresh list."
                else -> "Library access paused. Check browsing on the player."
            })
        else -> BrowseInvalidation(BrowseReset.NONE, null)
    }
}
