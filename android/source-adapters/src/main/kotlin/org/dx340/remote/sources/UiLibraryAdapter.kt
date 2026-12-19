package org.dx340.remote.sources

import org.json.JSONObject

interface UiLibraryAdapter {
    val enabled: Boolean
    val ready: Boolean
    val explanation: String
    val wakeEnabled: Boolean get() = false
    val needsWake: Boolean get() = false
    fun prepareScreen(stillAuthorized: () -> Boolean, done: (String?) -> Unit) =
        done(if (stillAuthorized()) null else "AUTHORIZATION_DENIED")
    /** Restore a previously issued page if needed, before validating or pausing another source. */
    fun prepareItem(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit) =
        prepareScreen(stillAuthorized, done)
    /** Only the companion supplies these validated, relative Music folder names. */
    fun playMusic(path: List<String>, stillAuthorized: () -> Boolean,
                  recheck: ((String?) -> Unit) -> Unit, done: (String?) -> Unit) = done("UNSUPPORTED_CAPABILITY")
    fun invalidateLibrary()
    fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, done: (JSONObject?, String?) -> Unit)
    val supportsAppleSections: Boolean get() = false
    val coverPreviews: Boolean get() = false
    val coveredRevision: String? get() = null
    fun lyrics(track: AppleLyrics.Track, stillCurrent: () -> Boolean,
               done: (AppleLyrics.Display?, String?) -> Unit) = done(null, "UNSUPPORTED_CAPABILITY")
    /** onFirstReturn is present only for the immediate section read after a cold start. */
    fun browseApple(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, known: Set<String>?,
                    onFirstReturn: (() -> Unit)?, gridReturn: Boolean, songQuery: String?,
                    done: (JSONObject?, String?) -> Unit) =
        if (songQuery != null) done(null, "UNSUPPORTED_CAPABILITY")
        else browse(parent, page, revision, stillAuthorized, done)
    fun validatePlayable(item: String, revision: String): String?
    fun play(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit)
    /** Optional fresh view of the same visible page. A click is never repeated to obtain it. */
    fun playAndRefresh(item: String, revision: String, stillAuthorized: () -> Boolean,
                       refresh: (JSONObject) -> Unit, done: (String?) -> Unit) =
        play(item, revision, stillAuthorized, done)
}
