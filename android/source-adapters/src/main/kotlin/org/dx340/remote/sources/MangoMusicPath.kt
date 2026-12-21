package org.dx340.remote.sources

/** Walk only the observed Internal Storage / Music subtree. A row number is never a selector. */
class MangoMusicPath(path: List<String>) {
    private val parts = listOf("Music") + path
    private val visited = mutableSetOf<String>()
    private var depth = 0
    private var rewound = false
    private var complete = false
    init {
        require(path.size in 1..MusicCatalog.MAX_DEPTH + 1 && path.all(MusicCatalog::validName) &&
            MusicCatalog.supported(path.last())) { "UNSUPPORTED_CAPABILITY" }
    }
    enum class Kind { FOLDER, PARENT, PLAY, NEXT, PREVIOUS }
    data class Step(val kind: Kind, val path: String, val name: String = "")
    private var visible = listOf<String>()
    private val target = parts.dropLast(1)

    /** Reuse a visible Music folder, including a sibling album. Only verified
     * parent crumbs are followed. Mango can pop just one page per click even
     * when its root crumb was selected. Never assume where a click landed. */
    fun startAtVisibleFolder(page: ParsedMangoUi): Boolean {
        if (depth != 0 || complete || visible.isNotEmpty() || page.storage != "internal") return false
        val labels = page.title.split(" / ")
        if (labels.first() != "Internal Storage" || labels.getOrNull(1) != "Music") return false
        val path = labels.drop(1)
        if (path.size > MusicCatalog.MAX_DEPTH + 1 || !path.all(MusicCatalog::validName)) return false
        val common = path.zip(target).takeWhile { (a, b) -> a == b }.size
        if (path.size > common && page.back == null) return false
        depth = common
        visible = path
        return true
    }

    /** Mango may restore a scrolled album after the player switches back
     * from another app. Keep an ordinary storage browse rooted at storage.
     * Only resume a file walk from a settled, explicitly rooted Music page. */
    fun resumeAfterLaunch(page: ParsedMangoUi, requestedStorage: String, stableMs: Long): Boolean =
        requestedStorage == "internal" && page.root != null && stableMs >= 300 && startAtVisibleFolder(page)

    fun next(page: ParsedMangoUi): Step {
        val folder = if (visible.size > depth) visible else parts.take(depth)
        require(!complete && page.storage == "internal" &&
            page.title == (listOf("Internal Storage") + folder).joinToString(" / ")) { "STALE_LIBRARY" }
        if (visible.size > depth) {
            val action = requireNotNull(page.back) { "STALE_LIBRARY" }
            visible = visible.dropLast(1)
            return Step(Kind.PARENT, action, visible.last())
        }
        val matches = page.rows.filter { it.title == parts[depth] }
        require(matches.size <= 1) { "SOURCE_ID_AMBIGUOUS" }
        val row = matches.singleOrNull()
        if (row != null) {
            complete = depth == parts.lastIndex
            require(if (complete) row.playable && !row.browsable else row.browsable && !row.playable) { "STALE_LIBRARY" }
            depth++
            rewound = false
            visited.clear()
            return Step(if (complete) Kind.PLAY else Kind.FOLDER, row.path, row.title)
        }
        // Mango sometimes retains an old scroll position. Rewind once and then scan forward.
        if (page.previous == null) rewound = true
        require(visited.size < 48 && visited.add("$rewound:${page.fingerprint}")) { "STALE_LIBRARY" }
        if (!rewound && page.previous != null) return Step(Kind.PREVIOUS, page.previous)
        return Step(Kind.NEXT, page.scroll ?: error("STALE_LIBRARY"))
    }
}
