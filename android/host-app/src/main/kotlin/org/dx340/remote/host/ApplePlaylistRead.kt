package org.dx340.remote.host

/** A loading header provides no evidence for navigation. It can delay
 * the first sample once, on a wake of a verified full playlist only. */
internal class ApplePlaylistRead(private val wakingFullPage: Boolean) {
    enum class Step { WAIT, CONFIRM, ACCEPT, REJECT }

    var first: ApplePlaylistCheck? = null
        private set
    var waited = false
        private set
    private var ended = false

    fun observe(view: ApplePlaylistCheck?, loading: Boolean): Step {
        if (ended) return Step.REJECT
        if (loading && wakingFullPage && view == null && !waited && first == null) {
            waited = true
            return Step.WAIT
        }
        val prior = first
        if (!loading && prior == null && view != null && view != ApplePlaylistCheck.INTACT) {
            first = view
            return Step.CONFIRM
        }
        ended = true
        return if (!loading && view != null &&
            (view == ApplePlaylistCheck.INTACT || prior?.confirm(view) != null)) Step.ACCEPT else Step.REJECT
    }
}
