package org.dx340.remote.protocol

import java.util.UUID

/** One independent lease per approved link. An address alone never revives old work. */
class AuthorizationSession {
    class Lease internal constructor(val controller: String) {
        internal var requests: CommandLedger? = null
    }

    private val active = linkedMapOf<String, Lease>()
    private var revision = UUID.randomUUID().toString()

    @Synchronized fun ordered(lease: Lease): CommandLedger {
        require(isCurrent(lease)) { "AUTHORIZATION_DENIED" }
        return lease.requests ?: CommandLedger.ordered().also { lease.requests = it }
    }

    @Synchronized fun ownershipRevision(): String = revision

    @Synchronized fun authorize(controller: String): Lease {
        require(controller.isNotBlank()) { "AUTHORIZATION_DENIED" }
        active[controller]?.let { return it }
        check(active.size < PeerAdmission.MAX_CONTROLLERS) { "CONTROLLER_LIMIT" }
        return Lease(controller).also {
            active[controller] = it
            revision = UUID.randomUUID().toString()
        }
    }

    /** Compatibility with v1 REQUEST_CONTROL. A valid request joins without evicting anyone. */
    @Synchronized fun takeControl(controller: String, expectedRevision: String): Lease {
        require(expectedRevision == revision) { "STALE_CONTROL" }
        return authorize(controller)
    }

    @Synchronized fun current(controller: String): Lease? = active[controller]
    @Synchronized fun isCurrent(lease: Lease?): Boolean = lease != null && active[lease.controller] === lease
    @Synchronized fun snapshot(): List<Lease> = active.values.toList()

    // A send failure can synchronously close a link. Never iterate the live map or
    // deliver a snapshot to a new connection at an old address.
    fun forEachCurrent(deliver: (Lease) -> Unit) {
        for (lease in snapshot()) if (isCurrent(lease)) deliver(lease)
    }

    @Synchronized fun revoke(controller: String) {
        val removed = active.remove(controller) ?: return
        removed.requests = null
        revision = UUID.randomUUID().toString()
    }

    @Synchronized fun clear() {
        active.values.forEach { it.requests = null }
        active.clear()
        revision = UUID.randomUUID().toString()
    }
}
