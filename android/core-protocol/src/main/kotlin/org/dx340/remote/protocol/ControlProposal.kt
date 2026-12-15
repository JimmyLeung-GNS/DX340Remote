package org.dx340.remote.protocol

/** A visible action consumes a proposal once; reconnects and timeouts never replay it. */
class ControlProposal {
    private var revision: String? = null
    val available get() = revision != null
    fun observeBusy(replyHost: String, expectedHost: String, value: String) {
        revision = value.takeIf { expectedHost.isNotEmpty() && replyHost == expectedHost && it.matches(Regex("[A-Za-z0-9-]{1,64}")) }
    }
    enum class Reply { PENDING, APPROVAL, OFFER, GRANTED, FAILED }

    /** Only for a matched access reply on the current host. Never infer a grant from metadata. */
    fun reply(operation: String, type: String, granted: Boolean, code: String,
              replyHost: String, expectedHost: String, value: String): Reply {
        clear()
        if (operation !in setOf("AUTHORIZE", "REQUEST_CONTROL") ||
            expectedHost.isBlank() || replyHost != expectedHost) return Reply.FAILED
        if (type == "ACCEPTED") return Reply.PENDING
        if (type == "RESULT" && granted) return Reply.GRANTED
        if (type != "ERROR" || operation != "AUTHORIZE") return Reply.FAILED
        if (code == "LOCAL_APPROVAL_REQUIRED") return Reply.APPROVAL
        if (code == "CONTROLLER_BUSY") observeBusy(replyHost, expectedHost, value)
        return if (available) Reply.OFFER else Reply.FAILED
    }

    fun consume(): String? = revision.also { revision = null }
    fun clear() { revision = null }
}
