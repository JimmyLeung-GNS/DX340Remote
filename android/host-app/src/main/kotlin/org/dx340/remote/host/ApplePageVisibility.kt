package org.dx340.remote.host

/**
 * Invalidate only. No screen actions, playback metadata, label reads or
 * navigation authority. A tap still requires a full, freshly verified page.
 */
internal object ApplePageVisibility {
    const val PLAYER = "com.apple.android.music:id/player_coordinator"
    private const val PREFIX = "com.apple.android.music:id/"
    private const val GROUP = "android.view.ViewGroup"
    private const val LIST = "androidx.recyclerview.widget.RecyclerView"
    private const val LINEAR = "android.widget.LinearLayout"

    private const val COMPOSE = "androidx.compose.ui.platform.ComposeView"
    private const val SCROLL = "android.widget.ScrollView"
    private val dialog = PREFIX + "dialogs_host" to COMPOSE
    private val gradients = PREFIX + "top_and_bottom_gradients" to COMPOSE
    private val player = PLAYER to GROUP
    private val bar = PREFIX + "floating_app_bar_container" to COMPOSE
    private val tabs = "" to GROUP
    private val details = PREFIX + "coordinator" to SCROLL
    private val playlist = PREFIX + "playlist_fragment_container" to SCROLL
    private val content = "" to COMPOSE

    enum class Surface { SECTION, PLAYLIST, COMPOSE_PAGE, PLAYER, OTHER_TAB }

    // Home doesn't have a library surface, and Search can look just like
    // an open album. Only a complete tab bar can contradict the issued page.
    data class Tab(val id: String, val type: String, val selected: Boolean, val clickable: Boolean)
    private val tabIds = setOf("home", "new", "radio", "library", "search").mapTo(mutableSetOf()) {
        PREFIX + "top_level_${it}_page"
    }
    fun outsideLibrary(children: List<Tab>): Boolean {
        if (children.size != tabIds.size ||
            children.any { it.type != "android.widget.FrameLayout" || it.selected == it.clickable } ||
            children.map { it.id }.toSet() != tabIds) return false
        val active = children.singleOrNull { it.selected } ?: return false
        return active.id != PREFIX + "top_level_library_page"
    }

    // Back from an Apple playlist leaves the SAME mini-player and window
    // in place. Only a complete, recognizable change of the public page
    // containers can retire the old rows. Child order varies on a redraw.
    fun surface(roots: List<Pair<String, String>>): Surface? {
        if (roots.size !in 5..6 || roots.distinct().size != roots.size ||
            !roots.containsAll(listOf(dialog, gradients, player, tabs))) return null
        return when {
            roots.size == 5 && content in roots -> Surface.COMPOSE_PAGE
            roots.size == 6 && bar in roots && playlist in roots -> Surface.PLAYLIST
            roots.size == 6 && bar in roots && details in roots -> Surface.SECTION
            else -> null
        }
    }

    fun changed(issued: Surface?, visible: Surface?): Boolean =
        visible == Surface.PLAYER || visible == Surface.OTHER_TAB ||
            issued != null && visible != null && issued != visible

    fun covered(children: List<Pair<String, String>>): Boolean {
        if (children.size !in 2..24 || children.any { it.first == PREFIX + "mini_player_content" }) return false
        fun has(name: String, type: String): Boolean {
            val match = children.singleOrNull { it.first == PREFIX + name }
            return match?.second == type
        }
        return has("player_controls", GROUP) &&
            (has("title", "android.widget.TextView") && has("subtitle", "android.widget.TextView") ||
                has("current_player_item", LINEAR)) ||
            has("queue_main_content", LIST) && has("current_player_item", LINEAR)
    }
}
