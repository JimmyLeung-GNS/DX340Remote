package org.dx340.remote.host

import android.content.Context
import org.dx340.remote.sources.UiLibraryAdapter
import org.json.JSONObject

class MangoUiAdapterProvider(private val context: Context) : UiLibraryAdapter {
    override fun invalidateLibrary() { service?.invalidateLibrary() }
    private val source = AssistedSource.MANGO
    override val enabled get() = context.getSharedPreferences(source.preferences, Context.MODE_PRIVATE).getBoolean("enabled", false)
    private val service get() = MangoAccessibilityService.instance
    private fun unboundIssue() = source.installationIssue(context) ?: "UI_PERMISSION_REQUIRED"
    private fun issue(): String? {
        if (!enabled) return "UI_MODE_DISABLED"
        val bound = service ?: return unboundIssue()
        return bound.readiness()
    }
    override val ready get() = issue() == null
    override val explanation: String get() {
        val problem = issue()
        return source.phoneHint(problem, problem == "UI_PERMISSION_REQUIRED" && source.hasAccess(context))
    }
    override fun browse(parent: String?, page: Int, revision: String?, stillAuthorized: () -> Boolean, done: (JSONObject?, String?) -> Unit) {
        if (!enabled) done(null, "UI_MODE_DISABLED")
        else service?.browse(parent, page, revision, stillAuthorized, done) ?: done(null, unboundIssue())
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
