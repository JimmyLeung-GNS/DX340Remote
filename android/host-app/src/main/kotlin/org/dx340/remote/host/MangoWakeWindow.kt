package org.dx340.remote.host

/**
 * Finishing the wake activity can make the display interactive before
 * Android exposes a focused, unobscured Mango window. Observe only. The
 * regular navigation code still has to verify every page and action.
 */
internal class MangoWakeWindow(
    private val now: () -> Long,
    private val later: (Long, () -> Unit) -> Unit,
    private val issue: () -> String?,
    private val window: () -> Sample,
    private val done: (String?) -> Unit
) {
    enum class State { LEAVING_WAKE, MANGO, OTHER, BLOCKED }
    data class Sample(val state: State, val id: Int? = null)

    private var started: Long? = null
    private var observed: Int? = null
    private var ended = false
    private var last: State? = null

    fun start() {
        check(started == null && !ended)
        started = now()
        checkWindow()
    }

    fun cancel(reason: String) = finish(reason)

    private fun finish(error: String?) {
        if (ended) return
        ended = true
        done(error)
    }

    private fun checkWindow() {
        if (ended) return
        issue()?.let { return finish(it) }
        if (now() - started!! !in 0L..1200L) return finish("UI_UNEXPECTED_SCREEN")
        val sample = try { window() } catch (_: Exception) { return finish("UI_UNEXPECTED_SCREEN") }
        val prior = last
        last = sample.state
        issue()?.let { return finish(it) }
        if (now() - started!! !in 0L..1200L) return finish("UI_UNEXPECTED_SCREEN")
        when (sample.state) {
            // Preserve the ordinary, guarded launch from another app. Never
            // bring Mango back if focus moved away after observing it here.
            State.OTHER -> return finish(if (observed == null) null else "UI_ACTION_INTERRUPTED")
            State.LEAVING_WAKE -> if (observed != null) return finish("UI_ACTION_INTERRUPTED")
            State.BLOCKED, State.MANGO -> {
                val id = sample.id ?: return finish("UI_UNEXPECTED_SCREEN")
                if (observed != null && observed != id) return finish("UI_ACTION_INTERRUPTED")
                observed = id
                if (prior == State.MANGO && sample.state == State.MANGO) return finish(null)
            }
        }
        later(140, ::checkWindow)
    }
}
