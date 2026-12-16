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
    override val ready get() = issue().let { it == null || (it == "UI_SCREEN_UNLOCK_REQUIRED" && wakeEnabled) }
    override fun prepareScreen(stillAuthorized: () -> Boolean, done: (String?) -> Unit) {
        val bound = service ?: return done(unboundIssue())
        val problem = issue()
        if (problem != null && problem != "UI_SCREEN_UNLOCK_REQUIRED") return done(problem)
        LibraryWake.prepare(bound, { enabled && service === bound && stillAuthorized() }, done)
    }
    override val explanation: String get() {
        val problem = issue()
        if ((problem == null || problem == "UI_SCREEN_UNLOCK_REQUIRED") && wakeEnabled)
            return "The player can wake for this request."
        return source.phoneHint(problem, problem == "UI_PERMISSION_REQUIRED" && source.hasAccess(context))
    }
    override val supportsAppleSections get() = enabled && service != null && AppleCovers.supported(context)
    override val coverPreviews get() = supportsAppleSections && AppleCovers.enabled(context)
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
        show(parent, page, revision, stillAuthorized, null, done)
    override fun browseWithCovers(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, known: Set<String>,
                                  done: (JSONObject?, String?) -> Unit) = show(parent, page, revision, stillAuthorized, known, done)
    private fun show(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, known: Set<String>?, done: (JSONObject?, String?) -> Unit) {
        prepareScreen(stillAuthorized) { issue ->
            if (issue != null) done(null, issue)
            else service?.browse(parent, page, revision, stillAuthorized, done, known) ?: done(null, unboundIssue())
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
