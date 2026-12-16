package org.dx340.remote.sources

import org.json.JSONObject

interface UiLibraryAdapter {
    val enabled: Boolean
    val ready: Boolean
    val explanation: String
    val wakeEnabled: Boolean get() = false
    fun prepareScreen(stillAuthorized: () -> Boolean, done: (String?) -> Unit) =
        done(if (stillAuthorized()) null else "AUTHORIZATION_DENIED")
    /** Only the companion supplies these validated, relative Music folder names. */
    fun playMusic(path: List<String>, stillAuthorized: () -> Boolean,
                  recheck: ((String?) -> Unit) -> Unit, done: (String?) -> Unit) = done("UNSUPPORTED_CAPABILITY")
    fun invalidateLibrary()
    fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, done: (JSONObject?, String?) -> Unit)
    val supportsAppleSections: Boolean get() = false
    val coverPreviews: Boolean get() = false
    fun lyrics(track: AppleLyrics.Track, stillCurrent: () -> Boolean,
               done: (AppleLyrics.Display?, String?) -> Unit) = done(null, "UNSUPPORTED_CAPABILITY")
    fun browseWithCovers(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, known: Set<String>,
                         done: (JSONObject?, String?) -> Unit) = browse(parent, page, revision, stillAuthorized, done)
    fun validatePlayable(item: String, revision: String): String?
    fun play(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit)
    /** Optional fresh view of the same visible page. A click is never repeated to obtain it. */
    fun playAndRefresh(item: String, revision: String, stillAuthorized: () -> Boolean,
                       refresh: (JSONObject) -> Unit, done: (String?) -> Unit) =
        play(item, revision, stillAuthorized, done)
}
