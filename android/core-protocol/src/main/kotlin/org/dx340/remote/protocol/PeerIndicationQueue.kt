package org.dx340.remote.protocol

/** Page reads are interactive. The cover requested automatically by a phone can wait. */
enum class ReplyPriority {
    CONTROL, CONTENT, ARTWORK;

    companion object {
        fun forOperation(operation: String): ReplyPriority = when (operation) {
            "GET_ARTWORK" -> ARTWORK
            "GET_LYRICS", "BROWSE", "GET_QUEUE" -> CONTENT
            else -> CONTROL
        }
    }
}

/** One OS indication in flight across a bounded set of peripheral connections. Main thread only. */
class PeerIndicationQueue<P>(
    private val schedule: (Long, () -> Unit) -> (() -> Unit),
    private val submit: (P, ByteArray) -> String?,
    private val failed: (P, String) -> Unit,
    private val peerLimit: Int = 2,
    private val frameLimit: Int = 12000,
    private val timeoutMs: Long = 10000,
    private val now: () -> Long = { System.nanoTime() / 1_000_000L },
    private val lyricProgress: (P) -> Unit = {}
) {
    // All fragments of a passive push share its submission state. Only a
    // whole message still waiting behind another indication can be dropped.
    private class Push(val watch: Boolean, val clockAt: Long?) {
        var started = false
    }
    // Only long, local lyric replies can offer a gap for a short visible timer.
    // The marker belongs to this transfer, never to a peer's next response.
    private class Transfer<P>(val start: Long, val count: Int, requestAt: Long?, val timerFrames: Int) {
        private val lookupMs = (start - (requestAt ?: start)).coerceIn(0L, 30_000L)
        var confirmed = 0
        val otherClocks = mutableMapOf<P, Long>()
        var lastOffer = start
        var afterClocks = false

        // At the observed rate, will the file alone use at least 24 of
        // the 30 seconds? The lookup and request also need time. Count
        // waiting behind other traffic, and recheck as the link recovers.
        fun slow(at: Long): Boolean = confirmed >= 3 && (at - start) * count >= confirmed * 24_000L

        // Only on a confirmed file boundary. Estimate the cost of the next
        // observation as well as the remaining file, including the lookup.
        fun canOffer(at: Long): Boolean {
            val age = at - start
            val late = age >= 18_000L
            if (age >= 22_000L || age + lookupMs >= 30_000L || confirmed == 0) return false
            if (late && count - confirmed < 2) return false
            val interval = if (late || slow(at)) 4_800L else 1_600L
            if (at - lastOffer < interval) return false
            // Let the first few ACKs settle before projecting the end.
            if (age + lookupMs < 10_000L) return true
            // At most one late slot. Reserve time for the request and
            // jitter even if this link did not spend long on the lookup.
            val budget = if (late) minOf(27_000L, 28_500L - lookupMs) else 30_000L - lookupMs
            return age * (count + timerFrames) <= confirmed * budget
        }
    }
    private data class Frame<P>(val peer: P, val bytes: ByteArray, val push: Push?,
                                val transfer: Transfer<P>?, val offerAfterAck: Boolean)
    private class Flight<P>(val frame: Frame<P>, var cancel: (() -> Unit)? = null)
    private val peers = mutableSetOf<P>()
    private val controls = ArrayDeque<Frame<P>>()
    private val content = ArrayDeque<Frame<P>>()
    private val artwork = ArrayDeque<Frame<P>>()
    private var contentBurst = 0
    private var flight: Flight<P>? = null
    private class Notice(var cancel: (() -> Unit)? = null)
    private val notices = mutableMapOf<P, Notice>()
    val pendingCount get() = controls.size + content.size + artwork.size + if (flight != null) 1 else 0
    val inFlightPeer get() = flight?.frame?.peer

    init { require(peerLimit > 0 && frameLimit > 0 && timeoutMs > 0) }

    // A lyric clock skips its own busy link. Activity on another remote should
    // not starve it on every tick. The OS still receives one frame at a time.
    private fun freeOfContent(peer: P): Boolean = peer in peers && inFlightPeer != peer &&
        content.none { it.peer == peer } && artwork.none { it.peer == peer }

    fun idle(peer: P): Boolean = freeOfContent(peer) && controls.none { it.peer == peer }

    // Gate only passive Mango observations. Each other reader keeps its own
    // opportunities, even if more than two controllers share the player.
    fun canSampleMangoTime(peer: P): Boolean {
        if (!freeOfContent(peer)) return false
        val at = now()
        // Once a waiting second is within 200 ms of expiry, another link
        // can still keep it behind an ACK. Allow a newer observation to
        // replace it. Never resample over a control or a started message.
        if (controls.any { it.peer == peer &&
                (it.push?.clockAt == null || it.push.started || at - it.push.clockAt < 800L) }) return false
        val transfer = content.firstOrNull()?.transfer ?: return true
        val previous = transfer.otherClocks[peer] ?: return true
        return !transfer.slow(at) || at - previous >= 1_500L
    }

    fun open(peer: P): Boolean {
        if (peer !in peers && peers.size >= peerLimit) return false
        peers.add(peer); return true
    }
    fun enqueue(peer: P, frames: List<ByteArray>, priority: ReplyPriority = ReplyPriority.CONTROL,
                watchUpdate: Boolean = false, localLyrics: Boolean = false, clockAt: Long? = null,
                lyricRequestAt: Long? = null): Boolean {
        if (peer !in peers) return false
        require(!(watchUpdate || clockAt != null) || priority == ReplyPriority.CONTROL)
        require(!localLyrics || priority == ReplyPriority.CONTENT)
        if (clockAt != null && frames.isNotEmpty()) {
            if (now() - clockAt !in 0L until 1_000L) return true
            if (controls.any { it.peer == peer && it.push?.clockAt != null && it.push.clockAt >= clockAt }) return true
            controls.removeAll { it.peer == peer && it.push?.clockAt != null && !it.push.started }
        }
        if (frames.size > frameLimit - pendingCount) { fail(peer, "OUTGOING_LIMIT"); return false }
        val target = when (priority) {
            ReplyPriority.CONTROL -> controls
            ReplyPriority.CONTENT -> content
            ReplyPriority.ARTWORK -> artwork
        }
        val update = if (watchUpdate || clockAt != null) Push(watchUpdate, clockAt) else null
        // Leave room for two timer frames below 208 bytes, including
        // previous v1 envelopes. Skip very narrow links altogether.
        val stride = when {
            !localLyrics || frames.isEmpty() -> 0
            frames.first().size >= 208 -> 3
            frames.first().size >= 112 -> 6
            else -> 0
        }
        val transfer = if (stride > 0 && frames.size > stride) {
            Transfer<P>(now(), frames.size, lyricRequestAt, if (frames.first().size >= 182) 1 else 2)
        } else null
        frames.forEachIndexed { index, bytes ->
            val offer = transfer != null && (index + 1) % stride == 0 && index != frames.lastIndex
            target.addLast(Frame(peer, bytes, update, transfer, offer))
        }
        pump(); return peer in peers
    }

    /** An idle hint may overtake a push waiting for another device's ACK.
     * Drop only whole, unstarted updates. Never truncate a fragmented message,
     * recall an OS submission, or discard a direct reply. */
    fun discardWaitingWatchUpdates(peer: P) {
        content.firstOrNull()?.transfer?.otherClocks?.remove(peer)
        controls.removeAll { it.peer == peer && it.push?.watch == true && !it.push.started }
    }
    fun discardWaitingClocks(peer: P) {
        content.firstOrNull()?.transfer?.otherClocks?.remove(peer)
        controls.removeAll { it.peer == peer && it.push?.clockAt != null && !it.push.started }
    }
    /**
     * Call after queuing the new owner's grant. The former controller may have
     * already closed locally while the peripheral still sees its connection.
     * Give its disconnect callback a chance to retire the link before submitting
     * a best-effort notice. Never abandon an indication already handed to Android.
     */
    fun notifyDisplaced(peer: P, send: () -> Unit) {
        if (peer !in peers) return
        cancelNotice(peer)
        val notice = Notice()
        notices[peer] = notice
        notice.cancel = schedule(1_000L) {
            if (notices[peer] === notice) {
                notices.remove(peer)
                if (peer in peers) send()
            }
        }
    }
    fun cancelNotice(peer: P) { notices.remove(peer)?.cancel?.invoke() }

    /** An already submitted value cannot be recalled. Drop only unsent values. */
    fun discardQueued(peer: P) {
        cancelNotice(peer)
        content.firstOrNull()?.transfer?.otherClocks?.remove(peer)
        controls.removeAll { it.peer == peer }
        content.removeAll { it.peer == peer }
        artwork.removeAll { it.peer == peer }
        if (artwork.isEmpty() || content.isEmpty()) contentBurst = 0
    }
    fun close(peer: P) {
        peers.remove(peer); discardQueued(peer)
        // Retain a tombstone for this OS submission until callback/deadline, even
        // after disconnect. Otherwise a new device's frame could overlap it.
        pump()
    }
    fun complete(peer: P, error: String? = null) {
        val current = flight ?: return
        if (current.frame.peer != peer) return
        clearFlight()
        val frame = current.frame
        val transfer = content.firstOrNull()?.transfer
        if (transfer != null) {
            if (error == null && frame.transfer === transfer) transfer.confirmed++
            // A different reader's timer can be waiting on every eligible
            // ACK. Finish that timer first. Retain only the opportunity on
            // this file, never a reading. An action or failed ACK cancels it.
            transfer.afterClocks = error == null && peer in peers &&
                ((frame.offerAfterAck && frame.transfer === transfer) ||
                    (transfer.afterClocks && frame.push?.clockAt != null))
        }
        if (error != null && peer in peers) return fail(peer, error)
        pump()
    }
    private fun offerLyricClock() {
        val next = content.firstOrNull() ?: return
        val transfer = next.transfer ?: return
        if (!transfer.afterClocks) return
        transfer.afterClocks = false
        if (next.peer !in peers || frameLimit - pendingCount < 2) return
        val at = now()
        if (transfer.canOffer(at)) {
            transfer.lastOffer = at
            runCatching { lyricProgress(next.peer) }
        }
    }
    fun stop() {
        notices.keys.toList().forEach(::cancelNotice)
        peers.clear(); controls.clear(); content.clear(); artwork.clear()
        contentBurst = 0
        clearFlight()
    }
    private fun clearFlight() {
        val previous = flight; flight = null; previous?.cancel?.invoke()
    }
    private fun fail(peer: P, reason: String) {
        close(peer); failed(peer, reason); pump()
    }
    // A long page must not starve a partially received cover. Give it one
    // frame per five contested slots so both message IDs keep making progress.
    // Control traffic still wins at every confirmed indication boundary.
    private fun nextControl(): Frame<P>? {
        while (controls.isNotEmpty()) {
            val frame = controls.removeFirst()
            val push = frame.push
            // The receivers only see age from their first fragment. Never
            // let a previous whole second look new after a slow peer's ACK.
            if (push?.clockAt != null && !push.started && now() - push.clockAt !in 0L until 1_000L) {
                while (controls.firstOrNull()?.push === push) controls.removeFirst()
                continue
            }
            return frame
        }
        return null
    }
    private fun nextContent(): Frame<P>? {
        if (artwork.isEmpty()) {
            contentBurst = 0
            return content.removeFirstOrNull()
        }
        if (content.isNotEmpty() && contentBurst < 4) {
            contentBurst++
            return content.removeFirst()
        }
        contentBurst = 0
        return artwork.removeFirst()
    }
    private fun pump() {
        if (flight != null) return
        val frame = nextControl() ?: run {
            // Expire unsent clocks before deciding the link is busy. The
            // callback can synchronously enqueue and submit a fresh timer.
            offerLyricClock()
            if (flight != null) return
            nextContent() ?: return
        }
        if (frame.peer !in peers) { pump(); return }
        if (frame.push?.clockAt != null && !frame.push.started) {
            val next = content.firstOrNull()
            if (next != null && next.peer != frame.peer) next.transfer?.otherClocks?.put(frame.peer, now())
        }
        frame.push?.started = true
        val token = Flight(frame); flight = token
        token.cancel = schedule(timeoutMs) {
            if (flight === token) {
                // A deadline is not an OS completion. Do not submit another
                // frame into a stack whose outstanding operation is unknown.
                // The transport must close/reset its server before reuse.
                stop()
                failed(frame.peer, "INDICATION_TIMEOUT")
            }
        }
        val error = try { submit(frame.peer, frame.bytes) } catch (_: Exception) { "SEND_FAILED" }
        if (error != null && flight === token) { clearFlight(); fail(frame.peer, error) }
    }
}
