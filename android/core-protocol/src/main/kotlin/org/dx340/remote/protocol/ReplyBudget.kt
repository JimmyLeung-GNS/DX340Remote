package org.dx340.remote.protocol

/** Pending-reply observation only; never extends a host lease or retries a command. */
object ReplyBudget {
    /** Only the first page of one of the four Apple Music sections can seek the grid. */
    fun supportsGridReturn(section: String?, page: Int, root: Boolean): Boolean =
        root && page == 0 && section in setOf("Playlists", "Artists", "Albums", "Songs")

    fun milliseconds(operation: String, item: String? = null, gridReturn: Boolean = false,
                     musicFile: Boolean = false): Long = when {
        operation == "GET_ARTWORK" -> 75000
        operation == "GET_LYRICS" && musicFile -> 30000
        operation == "PLAY_ITEM" && item?.startsWith("mango-ui:") == true -> 30000
        operation == "BROWSE" && gridReturn -> 20000
        else -> 12000
    }
}
