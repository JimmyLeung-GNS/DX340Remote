package org.dx340.remote.protocol

/** Bounded observations only. Never authorizes, sends or retries a command. */
class RequestJournal(private val capacity: Int = 256, private val nowMs: () -> Long) {
    init { require(capacity in 1..512) }
    private val origin = nowMs()
    private data class Entry(val id: String, val operation: String, val source: String, val start: Long,
        var accepted: Boolean = false, var acceptedAfter: Long? = null, var finishedAfter: Long? = null, var writeAcknowledgedAfter: Long? = null,
        var firstWriteSubmittedAfter: Long? = null, var submissionSeen: Boolean = false,
        var result: String = "pending", var terminalApplied: Boolean = false, var outcome: String = "none", var error: String? = null)
    private val entries = linkedMapOf<String, Entry>()
    private val connections = ArrayDeque<Map<String, Any?>>()
    private var evictedRequests = 0L
    private var evictedConnections = 0L
    private val playbackEvents = ArrayDeque<Map<String, Any?>>()
    private var evictedPlayback = 0L
    // Remember one output revision for comparison only. Never put it in a report.
    private data class Observation(val source: String, val state: String, val restart: Boolean, val revision: String?)
    private var previous: Observation? = null
    private fun elapsed(end: Long, start: Long): Long? = if (end >= start && start >= 0) end - start else null
    fun begin(id: String, operation: String, source: String) {
        if (!id.matches(Regex("[A-Za-z0-9_-]{1,64}")) || entries.containsKey(id)) return
        if (entries.size == capacity) { entries.remove(entries.keys.first()); evictedRequests++ }
        entries[id] = Entry(id, operation.takeIf { it in operations } ?: "OTHER", sourceCategory(source), nowMs())
    }
    fun phase(value: String) {
        val phase = value.takeIf { it in phases } ?: "other"
        if (connections.lastOrNull()?.get("phase") == phase) return
        if (connections.size == capacity) { connections.removeFirst(); evictedConnections++ }
        connections.addLast(mapOf("atMs" to elapsed(nowMs(), origin), "phase" to phase))
    }
    /** An authorized, live state receipt. No polling, route names, levels or track information. */
    fun playback(source: String, state: Int?, restart: Boolean, output: String?) {
        val category = when (state) {
            0 -> "none"
            1 -> "stopped"
            2 -> "paused"
            3 -> "playing"
            6 -> "buffering"
            7 -> "error"
            else -> "unknown"
        }
        val token = output?.takeIf { it.length == 32 && revision.matches(it) }
        val next = Observation(sourceCategory(source), category, restart, token)
        val last = previous
        if (next == last) return
        previous = next
        val change = when {
            token == null -> "unknown"
            last?.revision == null -> "baseline"
            last.revision == token -> "same"
            else -> "changed"
        }
        if (playbackEvents.size == minOf(capacity, 256)) { playbackEvents.removeFirst(); evictedPlayback++ }
        playbackEvents.addLast(mapOf("atMs" to elapsed(nowMs(), origin), "source" to next.source,
            "state" to category, "restart" to restart, "output" to change))
    }
    fun reply(id: String, type: String, outcome: String = "", error: String = ""): Map<String, Any?>? {
        val entry = entries[id]?.takeIf { it.result == "pending" } ?: return null
        if (type == "ACCEPTED") {
            if (entry.accepted) return null
            entry.accepted = true; entry.acceptedAfter = elapsed(nowMs(), entry.start)
        } else {
            entry.finishedAfter = elapsed(nowMs(), entry.start)
            entry.result = when (type) { "HELLO", "RESULT" -> "result"; "ERROR" -> "error"; else -> "other_reply" }
            entry.outcome = outcome.takeIf { it in setOf("observed", "dispatched") } ?: "none"
            entry.error = if (type == "ERROR") error.takeIf { it in errors } ?: "OTHER" else null
        }
        return snapshot(entry)
    }
    fun markTerminalApplied(id: String) {
        entries[id]?.takeIf { it.result in setOf("result", "error", "other_reply") }?.terminalApplied = true
    }
    fun writeAcknowledged(id: String) {
        val entry = entries[id]?.takeIf { it.writeAcknowledgedAfter == null && it.result in setOf("pending", "result", "error", "other_reply") } ?: return
        entry.writeAcknowledgedAfter = elapsed(nowMs(), entry.start)
    }
    fun writeSubmitted(id: String) {
        val entry = entries[id]?.takeIf { !it.submissionSeen && it.result in setOf("pending", "result", "error", "other_reply") } ?: return
        entry.submissionSeen = true
        entry.firstWriteSubmittedAfter = elapsed(nowMs(), entry.start)
    }
    fun finish(id: String, reason: String): Map<String, Any?>? {
        val entry = entries[id]?.takeIf { it.result == "pending" } ?: return null
        entry.result = reason.takeIf { it in endings } ?: "other"
        entry.finishedAfter = elapsed(nowMs(), entry.start)
        return snapshot(entry)
    }
    fun abandon(reason: String = "connection_lost"): List<Map<String, Any?>> {
        previous = null
        return entries.keys.toList().mapNotNull { finish(it, reason) }
    }
    private fun snapshot(e: Entry): Map<String, Any?> = linkedMapOf("id" to e.id, "operation" to e.operation, "source" to e.source,
        "startedMs" to elapsed(e.start, origin), "firstWriteSubmittedAfterMs" to e.firstWriteSubmittedAfter, "writeAcknowledgedAfterMs" to e.writeAcknowledgedAfter,
        "accepted" to e.accepted, "acceptedAfterMs" to e.acceptedAfter,
        "finishedAfterMs" to e.finishedAfter, "result" to e.result, "terminalApplied" to e.terminalApplied, "hostOutcome" to e.outcome, "error" to e.error)
    fun report(): Map<String, Any?> = linkedMapOf<String, Any?>("formatVersion" to 1, "clock" to "monotonic_ms_relative_to_model", "capacity" to capacity,
        "evictedRequests" to evictedRequests, "evictedConnections" to evictedConnections,
        "requests" to entries.values.map(::snapshot), "connections" to connections.map { it.toMap() }).apply {
            if (playbackEvents.isNotEmpty()) {
                put("evictedPlayback", evictedPlayback)
                put("playback", playbackEvents.map { it.toMap() })
            }
        }
    companion object {
        private val revision = Regex("[0-9a-f]{32}")
        private val operations = setOf("HELLO", "AUTHORIZE", "REQUEST_CONTROL", "GET_STATE", "GET_QUEUE", "GET_ARTWORK", "GET_LYRICS", "GET_CAPABILITIES", "LIST_SOURCES", "SUBSCRIBE_STATE", "SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK", "SELECT_SOURCE", "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME", "BROWSE", "SEARCH", "SET_SHUFFLE", "SET_REPEAT")
        // Wire source IDs are package names. Export only these fixed categories.
        private fun sourceCategory(source: String): String = when (source) {
            "com.ibasso.music", "mango" -> "mango"
            "com.apple.android.music", "apple" -> "apple"
            "none", "" -> source
            else -> "other"
        }
        private val errors = setOf("AUTHORIZATION_DENIED", "LOCAL_APPROVAL_REQUIRED", "CONTROLLER_BUSY", "STALE_HOST", "STALE_CONTROL", "STALE_REQUEST_SERIES", "REQUEST_EXPIRED", "REQUEST_ID_REUSED", "SESSION_LIMIT", "VOLUME_CONFIRMATION_REQUIRED", "VOLUME_NOT_OBSERVED", "INVALID_VOLUME_STEP", "CONTROL_REQUEST_USED", "STALE_SOURCE", "SOURCE_UNAVAILABLE", "SOURCE_NOT_READY", "SOURCE_BUSY", "UNSUPPORTED", "UNSUPPORTED_CAPABILITY", "MISSING_SOURCE", "SOURCE_TIMEOUT", "OTHER_SOURCE_PLAYING", "STALE_LIBRARY", "EXPIRED_ITEM", "STALE_QUEUE", "STALE_ARTWORK", "INVALID_REQUEST", "BAD_REQUEST", "MALFORMED_REQUEST", "PROTOCOL_MISMATCH", "STALE_VOLUME", "VOLUME_AT_BOUNDARY", "VOLUME_PROFILE_CHANGED", "VOLUME_VERIFICATION_REQUIRED", "VOLUME_SOURCE_NOT_READY", "UI_PERMISSION_REQUIRED", "UI_SCREEN_UNLOCK_REQUIRED", "UI_FOREGROUND_REQUIRED", "UI_SETUP_REQUIRED", "UI_UNEXPECTED_SCREEN", "UI_STORAGE_CONTEXT_REQUIRED", "UI_VERSION_UNVERIFIED", "UI_ACTIVE_PAGE_UNVERIFIED", "UI_TREE_CHANGED", "UI_ACTION_TIMEOUT", "UI_ACTION_INTERRUPTED", "UI_MODE_DISABLED", "UI_BUSY", "APPLE_SESSION_STARTED", "APPLE_SELECTION_UNCONFIRMED", "UI_PLAYER_COVERED", "APPLE_REGION_NOTICE", "OUTPUT_CHANGED", "MANGO_PLAYBACK_STOPPED", "MANGO_PLAYBACK_UNCONFIRMED", "LYRICS_UNAVAILABLE", "MUSIC_FOLDER_UNAVAILABLE", "RESPONSE_TOO_LARGE")
        private val phases = setOf("idle", "preparing", "searching", "choosing", "connecting", "retrying", "waiting", "approval", "busy", "switching", "moved", "connected", "permission", "bluetoothOff", "unsupported", "failed")
        private val endings = setOf("timeout", "send_failed", "connection_lost", "session_reset")
    }
}
