package org.dx340.remote.host

import android.content.Context
import org.dx340.remote.sources.UiLibraryAdapter
import org.dx340.remote.sources.AppleLyrics
import org.json.JSONObject

class AppleUiAdapterProvider(private val context: Context) : UiLibraryAdapter {
    override fun invalidateLibrary() { service?.invalidateLibrary() }
    private val source = AssistedSource.APPLE
    override val enabled get() = context.getSharedPreferences(source.preferences, Context.MODE_PRIVATE).getBoolean("enabled", false)
    private val service get() = AppleMusicAccessibilityService.instance
    private fun unboundIssue() = source.installationIssue(context) ?: "UI_PERMISSION_REQUIRED"
    private fun issue(): String? {
        if (!enabled) return "UI_MODE_DISABLED"
        val bound = service ?: return unboundIssue()
        return bound.readiness()
    }
    override val wakeEnabled get() = enabled && service != null && LibraryWake.permitted(context)
    override val needsWake get() = !LibraryWake.awake(context)
    override val ready get() = issue().let { it == null || (it == "UI_SCREEN_UNLOCK_REQUIRED" && wakeEnabled) }
    override fun prepareScreen(stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        val bound = service ?: return done(unboundIssue())
        val problem = issue()
        if (problem != null && problem != "UI_SCREEN_UNLOCK_REQUIRED") return done(problem)
        LibraryWake.prepare(bound, { enabled && service === bound && stillAuthorized() }, done)
    }
    override fun prepareItem(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit) =
        preparePage(item, revision, true, stillAuthorized, done = done)

    private fun preparePage(item: String, revision: String, play: Boolean, stillAuthorized: () -> Boolean,
                            requestedPage: Int? = null,
                            done: (String?) -> Unit) {
        val bound = service ?: return done(unboundIssue())
        val allowed = { enabled && service === bound && stillAuthorized() }
        if (!allowed()) return done("AUTHORIZATION_DENIED")
        // An expired page must not wake the device or bring an app forward.
        bound.pageIssue(item, revision, play, requestedPage)?.let { return done(it) }
        val waking = needsWake
        prepareScreen(allowed) { error ->
            if (error != null) done(error)
            else if (!allowed()) done("AUTHORIZATION_DENIED")
            else bound.preparePage(item, revision, play, allowed, done, waking)
        }
    }
    override val explanation: String get() {
        val problem = issue()
        if ((problem == null || problem == "UI_SCREEN_UNLOCK_REQUIRED") && wakeEnabled)
            return "The player can wake for this request."
        return source.phoneHint(problem, problem == "UI_PERMISSION_REQUIRED" && source.hasAccess(context))
    }
    override val supportsAppleSections get() = enabled && service != null && AppleCovers.supported(context)
    override val coverPreviews get() = supportsAppleSections && AppleCovers.enabled(context)
    override val coveredRevision get() = service?.coveredRevision
    override fun lyrics(track: AppleLyrics.Track, stillCurrent: () -> Boolean, done: (AppleLyrics.Display?, String?) -> Unit) {
        if (!supportsAppleSections) return done(null, "UNSUPPORTED_CAPABILITY")
        val bound = service ?: return done(null, unboundIssue())
        val allowed = { service === bound && supportsAppleSections && stillCurrent() }
        prepareScreen(allowed) { error ->
            if (error != null) done(null, error)
            else if (!allowed()) done(null, "EXPIRED_ITEM")
            else bound.readLyrics(track, allowed, done)
        }
    }
    override fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, done: (JSONObject?, String?) -> Unit) =
        browseApple(parent, page, revision, stillAuthorized, null, null, false, null, done)
    override fun browseApple(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean,
                             known: Set<String>?, onFirstReturn: (() -> Unit)?, gridReturn: Boolean, songQuery: String?,
                             done: (JSONObject?, String?) -> Unit) {
        fun ready(issue: String?, waking: Boolean = false) {
            if (issue != null) done(null, issue)
            else service?.browse(parent, page, revision, stillAuthorized, done, known, onFirstReturn, waking, gridReturn)
                ?: done(null, unboundIssue())
        }
        if ((parent == AppleSongSearch.PARENT || songQuery != null) &&
            !AppleSongSearch.validRequest(parent, page, revision, songQuery, supportsAppleSections && wakeEnabled))
            return done(null, "INVALID_ARGUMENT")
        if (parent == null || parent.startsWith("apple-downloads:")) return prepareScreen(stillAuthorized) { ready(it) }
        val bound = service ?: return done(null, unboundIssue())
        val waking = wakeEnabled && needsWake
        if (parent == ApplePlaylistCheck.PARENT) {
            if (page !in 0..1) return done(null, "INVALID_ARGUMENT")
            bound.preparingPlaylist()
        }
        preparePage(parent, revision.orEmpty(), false, stillAuthorized, page) { issue ->
            if (parent == AppleSongSearch.PARENT || parent == ApplePlaylistCheck.PARENT ||
                parent == AppleSectionReturn.FIRST_SONGS || parent == AppleSectionReturn.FIRST_PLAYLIST ||
                parent.startsWith(AppleSongWalk.PREFIX)) {
                val allowed = { service === bound && wakeEnabled && supportsAppleSections && stillAuthorized() }
                if (issue != null) done(null, issue)
                else if (!allowed()) done(null, "STALE_LIBRARY")
                else if (parent == AppleSongSearch.PARENT) bound.browse(parent, page, revision, allowed, done,
                    known, songQuery = songQuery)
                else if (parent == AppleSectionReturn.FIRST_SONGS || parent == AppleSectionReturn.FIRST_PLAYLIST)
                    bound.firstPage(parent, revision.orEmpty(), allowed, done)
                else if (parent.startsWith(AppleSongWalk.PREFIX)) bound.walkSongs(parent, page, revision.orEmpty(), allowed, done)
                else bound.checkPlaylist(revision.orEmpty(), page, allowed, done, waking)
            } else if (issue == "STALE_LIBRARY" && waking && page == 0 && service === bound &&
                stillAuthorized() && wakeEnabled && supportsAppleSections) {
                bound.returnToSection(parent, revision.orEmpty(), { service === bound && wakeEnabled &&
                    supportsAppleSections && stillAuthorized() }, done)
            } else ready(issue, waking && service === bound && wakeEnabled && supportsAppleSections)
        }
    }
    override fun validatePlayable(item: String, revision: String): String? {
        if (!enabled) return "UI_MODE_DISABLED"
        val bound = service ?: return unboundIssue()
        return bound.validatePlayable(item, revision)
    }
    override fun playAndRefresh(item: String, revision: String, stillAuthorized: () -> Boolean,
                                refresh: (JSONObject) -> Unit, done: (String?) -> Unit) {
        if (!enabled) done("UI_MODE_DISABLED")
        else service?.play(item, revision, stillAuthorized, done, refresh) ?: done(unboundIssue())
    }
    override fun play(item: String, revision: String, stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        if (!enabled) done("UI_MODE_DISABLED")
        else service?.play(item, revision, stillAuthorized, done) ?: done(unboundIssue())
    }
}
