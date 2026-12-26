package org.dx340.remote.sources

import org.dx340.remote.protocol.AuthorizationSession
import org.dx340.remote.protocol.PeerAdmission

/**
 * Main thread only. Share a single pending automatic Music read, never its
 * completed text, an explicit version choice or an accessibility request.
 * Each authorized controller keeps its own request ID and delivery check.
 */
internal class MusicLyricReads(
    private val start: (MusicLyrics.Binding, Boolean, () -> Boolean,
                        (String?, String?) -> Unit) -> (() -> Unit)?
) {
    private class Reader(val valid: () -> Boolean, val done: (String?, String?) -> Unit)
    private class Search(val binding: MusicLyrics.Binding, val standalone: Boolean) {
        val readers = linkedMapOf<AuthorizationSession.Lease, Reader>()
        var cancel: (() -> Unit)? = null
    }

    private var active: Search? = null

    fun read(binding: MusicLyrics.Binding, standalone: Boolean, owner: AuthorizationSession.Lease,
             valid: () -> Boolean, done: (String?, String?) -> Unit) {
        if (!valid()) return done(null, "EXPIRED_ITEM")
        val prior = active
        if (prior != null && prior.binding == binding && prior.standalone == standalone &&
            prior.readers.values.any { it.valid() }) {
            if (owner in prior.readers || prior.readers.size >= PeerAdmission.MAX_CONTROLLERS)
                return done(null, "SOURCE_BUSY")
            prior.readers[owner] = Reader(valid, done)
            return
        }

        val search = Search(binding, standalone)
        search.readers[owner] = Reader(valid, done)
        active = search
        if (prior != null) expire(prior)
        if (active !== search) return
        val allowed = { active === search && search.readers.values.any { it.valid() } }
        search.cancel = start(binding, standalone, allowed) { text, issue ->
            if (active !== search) return@start
            // A reply can synchronously close a link or change the source.
            active = null
            for (reader in search.readers.values) {
                if (!reader.valid()) reader.done(null, "EXPIRED_ITEM")
                else reader.done(if (issue == null) text else null, issue)
            }
        }
    }

    fun observe(key: String?) {
        val search = active ?: return
        if (key == search.binding.key) return
        active = null
        expire(search)
    }

    fun remove(owner: AuthorizationSession.Lease) {
        val search = active ?: return
        val reader = search.readers.remove(owner) ?: return
        if (search.readers.isEmpty()) {
            active = null
            search.cancel?.invoke()
        }
        reader.done(null, "EXPIRED_ITEM")
    }

    private fun expire(search: Search) {
        search.cancel?.invoke()
        search.readers.values.forEach { it.done(null, "EXPIRED_ITEM") }
    }
}
