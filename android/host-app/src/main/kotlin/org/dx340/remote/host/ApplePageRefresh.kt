package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/**
 * Read-only continuation of one accepted Apple Music click. The initial dialog
 * check can lose its final snapshot while the playing indicator is redrawn.
 * In that case discard every old sample and require a complete new proof in
 * the ordinary renewal budget. There is deliberately no way to click here.
 */
internal class ApplePageRefresh<T, R : Any>(
    private val before: ParsedAppleUi,
    private val window: Int,
    private val now: () -> Long,
    private val later: (Long, () -> Unit) -> Unit,
    private val authorized: () -> Boolean,
    private val read: () -> Sample<T>,
    private val build: (T) -> R,
    private val done: (String?, R?) -> Unit
) {
    data class Sample<T>(val value: T, val window: Int, val nodes: List<UiNode>,
                         val focused: Boolean, val downloaded: Boolean, val emptyPlaylist: Boolean = false)
    companion object { const val UNCONFIRMED = "APPLE_SELECTION_UNCONFIRMED" }

    private val deadline = now() + 4200
    private val proof = ApplePageRenewal(before, window, deadline)
    private var started = false
    private var finished = false
    private var interruptedReads = 0
    private var sawEmptyPlaylist = false
    private var unresolved: String? = null

    val layout get() = proof.layout
    val redraws get() = proof.redraws
    var discardedRedraw = false
        private set
    var status = "preparing"
        private set

    fun start(issue: String?, latest: ParsedAppleUi?) {
        check(!started && !finished)
        started = true
        if (issue != null && issue != "UI_TREE_CHANGED") {
            finish("post:$issue", issue)
            return
        }
        if (issue != null) unresolved = UNCONFIRMED
        when {
            !current() -> return
            issue != null -> later(150) { checkPage(null) }
            latest != null -> later(200) { checkPage(latest) }
            else -> checkPage(null)
        }
    }

    fun cancel() = finish("cancelled")

    private fun finish(result: String, error: String? = unresolved, value: R? = null) {
        if (finished) return
        finished = true
        status = result
        done(error, value)
    }

    private fun current(): Boolean {
        if (finished) return false
        if (now() > deadline) finish("expired")
        else if (!authorized()) finish("authority-changed")
        return !finished
    }

    private fun canDiscardRedraw(page: ParsedAppleUi): Boolean {
        if (before.layer !in setOf("0.1", "0.2") || page.layer != "0.3" ||
            before.visibleAlbumFingerprint == null || before.collectionSize == null ||
            before.collectionSize != page.collectionSize || before.playlist || page.playlist ||
            before.downloadedRoot || page.downloadedRoot || before.hiddenTitle || page.hiddenTitle ||
            before.previous != null || page.previous != null || before.back == null || page.back == null ||
            before.scroll == null || page.scroll == null || before.rows.size < 2 ||
            before.identities.distinct().size != before.rows.size ||
            before.trackNumbers.size != before.rows.size || page.trackNumbers.size != before.rows.size ||
            before.rows.size != page.rows.size) return false
        // The proof has already checked exact title and all full row identities.
        // Do not wait out a visible renumbering or a changed download action.
        return before.rows.indices.all { i ->
            val row = before.rows[i]
            val next = page.rows[i]
            row.playable && !row.browsable && row.copy(path = next.path) == next &&
                row.path == "${before.layer}.0.0.0.${i + 2}" && next.path == "0.3.0.0.0.${i + 2}" &&
                (before.trackNumbers[i] == null || before.trackNumbers[i] == (i + 1).toString()) &&
                (page.trackNumbers[i] == null || page.trackNumbers[i] == (i + 1).toString())
        }
    }

    private fun checkPage(previous: ParsedAppleUi?) {
        if (!current()) return
        val sample = try {
            read()
        } catch (e: Exception) {
            if (!sawEmptyPlaylist && e.message == "UI_TREE_CHANGED" && interruptedReads++ < 2 && current()) {
                later(150) { checkPage(null) }
            } else finish("unavailable")
            return
        }
        if (!current()) return
        val parsed = try {
            // A source error may appear during the renewal itself, including
            // in a new window. Report it even when no new IDs can be issued.
            AppleUiModel.postDispatchFailure(sample.nodes)?.let {
                finish("dialog", it)
                return
            }
            if (sample.window != window || !sample.focused) {
                finish("window-changed")
                return
            }
            if (sample.emptyPlaylist) {
                // Two empty views can only permit a later user-initiated read.
                // A restored page instead starts a new two-sample proof.
                if (!before.playlist || !sample.downloaded || unresolved != null || interruptedReads != 0) {
                    finish("unavailable")
                } else if (sawEmptyPlaylist) {
                    finish(if (previous == null) "check-only" else "unavailable")
                } else {
                    sawEmptyPlaylist = true
                    later(300) { checkPage(null) }
                }
                return
            }
            AppleUiModel.parse(sample.nodes, sample.downloaded, before)
        } catch (_: Exception) {
            finish("unavailable")
            return
        }
        val decision = proof.observe(previous, parsed, sample.window, authorized(), now())
        // On the DX340, Compose can be moving a numbered album behind the
        // mini-player at the very first read. This snapshot cannot supply
        // controls or contribute to the two-read proof, even if repeated.
        if (decision == ApplePageRenewal.Decision.ACTIONS_CHANGED && previous == null &&
            !discardedRedraw && canDiscardRedraw(parsed)) {
            discardedRedraw = true
            later(250) { checkPage(null) }
            return
        }
        when (decision) {
            ApplePageRenewal.Decision.READ_AGAIN -> later(300) { checkPage(parsed) }
            ApplePageRenewal.Decision.PUBLISH -> {
                if (!current()) return
                val value = try {
                    build(sample.value)
                } catch (_: Exception) {
                    finish("unavailable")
                    return
                }
                if (current()) finish("published", null, value)
            }
            else -> finish(decision.status)
        }
    }
}
