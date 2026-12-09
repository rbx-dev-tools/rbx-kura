-- Constants of the transactions module (design 5.2 and 11.4). None is final: the bench fixes them.
local TransactionTypes = require("./TransactionTypes")

-- Seconds before a call to the decision store that failed is made again.
local DECISION_RETRY_SECONDS: { number } = { 0.5, 1, 2, 4 }
table.freeze(DECISION_RETRY_SECONDS)

-- Refusals of the steps of a committed transaction that pass by themselves: the lease reopens
-- with the next saved write, the session ends. Any other refusal is a defect (this build cannot
-- run a step it stored, a plug-in whose `changeBlocked` throws answers "PluginFailed"): the
-- transaction stays stored and reserved, and is counted and reported.
local TRANSIENT_REASONS: { [string]: boolean } = {
    NotConfirmed = true,
    Closing = true,
    Closed = true,
    NotLoaded = true,
    Releasing = true,
}
table.freeze(TRANSIENT_REASONS)

-- `changeBlocked` is what keeps every change away from a reserved slice, so that the steps a
-- prepare accepted are still accepted at the resolve.
local REQUIRED_HOOKS: { string } = { "merge", "afterSave", "resolveOnLoad", "changeBlocked" }
table.freeze(REQUIRED_HOOKS)

-- What each limit of the config accepts (`resolveLimits`). Outside, `create` raises: a limit is
-- never silently replaced by its default.
--   abortSeconds     a coordinator keeps its records reserved this long at most before it asks
--                    for the abort; past five minutes a player waits on a trade for nothing.
--   outcomesKept     at least one: the write that records an outcome must keep it, or the
--                    coordinator never sees it and the record stays Busy for the session. Each
--                    one takes about 45 bytes of every record that traded (a job id of 36
--                    characters).
--   maxParticipants  each participant costs two record writes, one after the other.
local LIMIT_RANGES: { [string]: TransactionTypes.LimitRange } = {
    abortSeconds = { low = 1, high = 300, whole = false },
    outcomesKept = { low = 1, high = 100, whole = true },
    maxParticipants = { low = 1, high = 32, whole = true },
}
table.freeze(LIMIT_RANGES)

return table.freeze({
    -- The zone of `meta` the module owns: the pending transaction of the record and the outcomes
    -- it remembers. One zone, so that one merge sees both.
    ZONE = "tx",
    PLUGIN_NAME = "transactions",
    -- The store kind of the built-in decision store, given to the naming function (N3):
    -- "<game>.decisions.<env>.v<n>".
    DECISION_KIND = "decisions",

    -- A coordinator whose prepares took longer than this asks for the abort (T6).
    ABORT_SECONDS = 20,
    -- The outcomes a record remembers. A prepare older than these is refused by the revision
    -- check of write 2 anyway; a report older than these stays `unresolved`.
    OUTCOMES_KEPT = 20,
    MAX_PARTICIPANTS = 4,

    -- Calls to the decision store: tries in a row, then the wait between two rounds of tries of a
    -- transaction this server still holds undecided.
    DECISION_TRIES = 4,
    DECISION_RETRY_SECONDS = DECISION_RETRY_SECONDS,
    DECISION_RETRY_LAST_SECONDS = 8,
    DECISION_RETRY_JITTER = 0.25,
    UNDECIDED_RETRY_SECONDS = 10,
    -- How long a shutdown waits for the transactions in flight, under the few seconds the core
    -- gives a plug-in.
    CLOSE_SECONDS = 4,
    CLOSE_POLL_SECONDS = 0.1,
    TRANSIENT_REASONS = TRANSIENT_REASONS,
    -- The hooks of a plug-in the module cannot keep its guarantees without.
    REQUIRED_HOOKS = REQUIRED_HOOKS,
    LIMIT_RANGES = LIMIT_RANGES,

    -- Between the store name of an instance other than the first and a record name, in the name of
    -- a participant (design 36.4): "Worlds:world/ww-1". In no store name and no record name.
    MEMBER_SEPARATOR = ":",
    -- A decision key is "<job id>.<n>": under the 50 characters of a key name.
    ID_SEPARATOR = ".",
})
