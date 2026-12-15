package org.dx340.remote.sources

import org.json.JSONObject

interface UiLibraryAdapter {
    val enabled: Boolean
    val ready: Boolean
    val explanation: String
    fun invalidateLibrary()
    fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, done: (JSONObject?, String?) -> Unit)
    fun validatePlayable(item: String, revision: String): String?
    fun play(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit)
    /** Optional fresh view of the same visible page. A click is never repeated to obtain it. */
    fun playAndRefresh(item: String, revision: String, stillAuthorized: () -> Boolean,
                       refresh: (JSONObject) -> Unit, done: (String?) -> Unit) =
        play(item, revision, stillAuthorized, done)
}
