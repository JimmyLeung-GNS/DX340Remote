package org.dx340.remote.host

import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/**
 * The first tap can request the previous page after the phone has
 * preloaded more songs. Apple Music may have replaced the scrolled page
 * during sleep. Resolve only a failed read, before dispatching any action.
 */
internal class ApplePlaylistReturn private constructor(
    private val child: AppleSectionReturn.Child, private val issued: ParsedAppleUi
) {
    enum class Step { READ, REOPEN, REJECT }

    companion object {
        fun start(waking: Boolean, kind: String?, page: Int, requested: Int, issue: String?,
                  child: AppleSectionReturn.Child?, issued: ParsedAppleUi): ApplePlaylistReturn? {
            if (!waking || kind != "previous" || page != 1 || requested != 0 ||
                issue !in setOf("UI_UNEXPECTED_SCREEN", "STALE_LIBRARY") ||
                child == null || !child.canReturnFrom(issued)) return null
            return ApplePlaylistReturn(child, issued)
        }
    }

    private var initial = true
    private var seen: ApplePlaylistCheck? = null
    private var ended = false
    val empty get() = seen == ApplePlaylistCheck.EMPTY

    // A single incomplete read can precede the two full, matching samples.
    // An overlay, different owner, missing row or another gap ends the check.
    fun observe(nodes: List<UiNode>): Step {
        if (ended) return Step.REJECT
        val first = initial
        initial = false
        val top = child.inspectFirst(nodes)
        if (first && top == null && ApplePlaylistCheck.loading(issued, nodes)) return Step.READ
        if (top != null && seen == null) {
            seen = top
            return Step.READ
        }
        ended = true
        return if (top != null && top == seen) Step.REOPEN else Step.REJECT
    }
}
