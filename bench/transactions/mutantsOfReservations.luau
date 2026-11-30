-- The mutants of the reservation of a transaction's slices: how long it lasts, whose steps go
-- through it, and what a release, a listener or a broken plug-in meets. See `mutants.luau`.
local TradeTypes = require("./TradeTypes")

local RESERVED = "return slice == nil or table.find(hold.prepared.slices, slice) ~= nil"

local mutants: { TradeTypes.Mutant } = {
    -- reserves
    -- An aborted transaction keeps its slices: the release of a player who left goes without them.
    { file = "reserves", old = 'if hold == nil or hold.decision == "aborted" then', new = "if hold == nil then" },
    -- Reserved until a saved write, as before: the collectors of a player who leaves right after
    -- a trade are never called.
    {
        file = "reserves",
        old = 'if phase == "asked" or phase == "resolved" then\n        return false',
        new = `if phase == "resolved" then\n        return false\n    elseif phase == "asked" then\n        {RESERVED}`,
    },
    -- The reservation is lifted while the steps run, the trick the core no longer needs.
    {
        file = "reserves",
        old = 'if phase == "asked" or phase == "resolved" then',
        new = 'if phase == "asked" or phase == "resolved" or phase == "applying" then',
    },
    { file = "reserves", old = RESERVED, new = "return true" },
    { file = "reserves", old = RESERVED, new = "return slice == nil" },

    -- applyDecision: whose steps, in which order, and what is said of a refusal
    -- Decided steps asked for by nobody: the core refuses them.
    {
        file = "applyDecision",
        old = 'tried = host.steps(hold.session, prepared.steps, "decided", counterpart, state.plugin)',
        new = 'tried = host.steps(hold.session, prepared.steps, "decided", counterpart, nil)',
    },
    -- The resolution is not in memory when the steps tell their listeners.
    {
        file = "applyDecision",
        old = '        askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })\n        local tried',
        new = "        local tried",
    },
    -- Steps that were refused leave their resolution asked for: the next write records `applied`
    -- with nothing applied.
    {
        file = "applyDecision",
        old = "host.setZone(hold.session, TransactionFormat.ZONE, before)",
        new = "host.setZone(hold.session, TransactionFormat.ZONE, host.zone(hold.session, TransactionFormat.ZONE))",
    },
    -- A hold a save resolved from inside its steps goes back to "asked".
    { file = "applyDecision", old = 'if hold.phase == "applying" then', new = "if true then" },
    -- The report of a step that threw loses the stack the host kept.
    {
        file = "applyDecision",
        old = "local said: unknown = if tried ~= nil then tried.detail else thrown",
        new = "local said: unknown = thrown",
    },
    {
        file = "applyDecision",
        old = "local detail = if said ~= nil then `{reason}: {tostring(said)}` else reason",
        new = "local detail = reason",
    },

    -- resolveInMemory: called back from inside its own steps, it applies them again.
    {
        file = "resolveInMemory",
        old = 'elseif phase == "applying" then\n        -- Called back from inside its own steps: they are not done yet.\n        return false',
        new = 'elseif phase == "applying" then\n        return applyDecision(state, hold, decision, false)',
    },

    -- runTransaction: the decision of a participant that is leaving
    { file = "runTransaction", old = 'elseif hold.phase == "prepared" then', new = "elseif false then" },
    {
        file = "runTransaction",
        old = 'hold.phase, hold.decision = "decided", decision',
        new = 'hold.phase = "decided"',
    },

    -- TransactionFormat: a broken plug-in is waited for as a lease that reopens, uncounted.
    {
        file = "TransactionFormat",
        old = "    Releasing = true,\n}",
        new = "    Releasing = true,\n    PluginFailed = true,\n}",
    },
}

return mutants
