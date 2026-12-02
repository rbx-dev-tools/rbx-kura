-- The limits of the module: what the game's configuration sets, the defaults of `InboxFormat` for
-- the rest.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")

local function limitsOf(config: InboxTypes.Config?): InboxTypes.Limits
    local given: InboxTypes.Config = config or {}
    return {
        inboxMaxEntries = given.inboxMaxEntries or InboxFormat.INBOX_MAX_ENTRIES,
        inboxMaxPerSender = given.inboxMaxPerSender or InboxFormat.INBOX_MAX_PER_SENDER,
        outboxMaxEntries = given.outboxMaxEntries or InboxFormat.OUTBOX_MAX_ENTRIES,
        sentKept = given.sentKept or InboxFormat.SENT_KEPT,
        appliedMaxPartners = given.appliedMaxPartners or InboxFormat.APPLIED_MAX_PARTNERS,
        appliedKeepSeconds = given.appliedKeepSeconds or InboxFormat.APPLIED_KEEP_SECONDS,
        parkedMaxEntries = given.parkedMaxEntries or InboxFormat.PARKED_MAX_ENTRIES,
    }
end

return limitsOf
