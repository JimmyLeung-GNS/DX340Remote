package org.dx340.remote.sources

import org.json.JSONObject
import java.util.UUID

/** Main-thread boundary between a deliberate playback gesture and an Android sink change.
 * A revision identifies an observation, never the headset or an approved controller. */
internal class PlaybackOutput {
    var revision = newRevision()
        private set
    var changes = 0L
        private set

    private fun newRevision() = UUID.randomUUID().toString().replace("-", "")

    fun changed() {
        changes++
        revision = newRevision()
    }

    /** v1 clients without the optional echo are still checked throughout local preparation. */
    fun matches(op: String, args: JSONObject): Boolean {
        if (op == "PLAY_ADJACENT" || (op == "PLAY_QUEUE_ITEM" && args.has("mode")) ||
            (op == "ADJUST_VOLUME" && args.has("targetVolume"))) {
            return args.opt("outputRevision") == revision
        }
        if (!args.has("outputRevision")) return true
        return when (op) {
            "SET_PLAYING" -> args.opt("playing") == false || args.opt("outputRevision") == revision
            "PLAY_ITEM", "PLAY_QUEUE_ITEM", "NEXT", "PREVIOUS", "SEEK" -> args.opt("outputRevision") == revision
            else -> true
        }
    }

    /** The existing source APIs accept a Boolean guard. Preserve the real reason for
     * cancellation at the reply boundary, including a change after a possible click.
     * Completion consumes the guard. A late callback can never play or publish again. */
    fun protect(
        authorized: () -> Boolean,
        done: (String?) -> Unit,
        start: (valid: () -> Boolean, finish: (String?) -> Unit) -> Unit
    ) {
        val captured = revision
        var finished = false
        fun valid() = !finished && captured == revision && authorized()
        fun finish(issue: String?) {
            if (finished) return
            finished = true
            done(when {
                !authorized() -> "AUTHORIZATION_DENIED"
                captured != revision -> "OUTPUT_CHANGED"
                else -> issue
            })
        }
        if (valid()) start(::valid, ::finish) else finish("AUTHORIZATION_DENIED")
    }
}
