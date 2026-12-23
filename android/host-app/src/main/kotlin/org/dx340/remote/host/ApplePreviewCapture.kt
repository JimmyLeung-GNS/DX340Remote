package org.dx340.remote.host

/** A throttled screenshot produced no pixels. Give that page one later
 * opportunity, strictly inside the caller's existing 1100 ms cutoff.
 * The caller verifies the page again on success before decoding any crop. */
internal class ApplePreviewCapture(
    private val clock: () -> Long,
    private val later: (Long, () -> Unit) -> Unit,
    private val confirm: () -> Boolean,
    private val finish: (String) -> Unit,
) {
    private var retry: (() -> Unit)? = null
    private var until = 0L

    fun start(take: () -> Unit) {
        until = clock() + 900
        retry = take
        attempt(take)
    }

    private fun attempt(take: () -> Unit) {
        try { take() } catch (_: Exception) { finish("unavailable") }
    }

    fun failed(throttled: Boolean, code: String) {
        val next = retry
        retry = null
        if (!throttled || next == null || clock() + 400 >= until) return finish(code)
        later(400) {
            // A live tree check can itself consume the rest of the budget.
            if (clock() >= until || !confirm()) finish("unverified")
            else if (clock() < until) attempt(next)
            else finish("timeout")
        }
    }
}
