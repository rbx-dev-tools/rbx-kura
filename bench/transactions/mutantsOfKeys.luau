-- The mutants of what the transactions module writes in the keys and reads back: the zone `tx`
-- of a record, the decision key, the sweep. See `mutants.luau`.
local TradeTypes = require("./TradeTypes")

local PREPARE = "elseif prepare ~= nil and pending == nil and foreign == nil and resolved[prepare.id] == nil then"

local mutants: { TradeTypes.Mutant } = {
    -- mergeTransaction
    { file = "mergeTransaction", old = "if resolved[resolve.id] == nil then", new = "if true then" },
    { file = "mergeTransaction", old = "count += 1", new = "count += 0" },
    {
        file = "mergeTransaction",
        old = "if pending ~= nil and pending.id == resolve.id then",
        new = "if pending ~= nil then",
    },
    {
        file = "mergeTransaction",
        old = "if pending ~= nil and pending.id == resolve.id then",
        new = "if false then",
    },
    {
        file = "mergeTransaction",
        old = PREPARE,
        new = "elseif prepare ~= nil and pending == nil and foreign == nil then",
        model = "PrepareIgnoresOutcome",
    },
    {
        file = "mergeTransaction",
        old = PREPARE,
        new = "elseif prepare ~= nil and foreign == nil and resolved[prepare.id] == nil then",
    },
    {
        file = "mergeTransaction",
        old = PREPARE,
        new = "elseif prepare ~= nil and pending == nil and resolved[prepare.id] == nil then",
    },
    { file = "mergeTransaction", old = PREPARE, new = "end if " .. string.sub(PREPARE, 8) },
    {
        file = "mergeTransaction",
        old = "{ outcome = resolve.outcome, n = count }",
        new = '{ outcome = "aborted", n = count }',
    },
    { file = "mergeTransaction", old = "while held > kept do", new = "while held > kept + 1 do" },
    {
        file = "mergeTransaction",
        old = "recorded.n < resolved[oldest].n then",
        new = "recorded.n > resolved[oldest].n then",
    },
    { file = "mergeTransaction", old = "if carried == nil and held == 0 then", new = "if carried == nil then" },
    { file = "mergeTransaction", old = "if carried == nil and held == 0 then", new = "if held == 0 then" },
    -- An unreadable pending state dropped by the next write: a lock lifted without its abort.
    {
        file = "mergeTransaction",
        old = "local carried: unknown = if pending ~= nil then storedPrepared(pending) else foreign",
        new = "local carried: unknown = if pending ~= nil then storedPrepared(pending) else nil",
        model = "LiftWithoutAbort",
    },

    -- readZone
    { file = "readZone", old = "highest = math.max(highest, n)", new = "highest = 0" },
    -- An aborted outcome, stored as `-n`, read as applied.
    { file = "readZone", old = "if signed > 0 then", new = "if signed ~= 0 then" },
    {
        file = "readZone",
        old = "if pending == nil and fields.pending ~= nil then",
        new = "if false then",
        model = "LiftWithoutAbort",
    },

    -- decideTransform, readDecision, acknowledgeTransform
    { file = "decideTransform", old = "if held ~= nil then", new = "if false then" },
    {
        file = "decideTransform",
        old = "return held, held.state",
        new = "return held, want",
        model = "ReportFromMarker",
    },
    { file = "decideTransform", old = "state = want,", new = 'state = "committed",' },
    { file = "decideTransform", old = "acknowledged = {},", new = "acknowledged = { [participants[1]] = true }," },
    {
        file = "readDecision",
        old = 'if type(record) == "string" and done == true then',
        new = 'if type(record) == "string" then',
    },
    {
        file = "acknowledgeTransform",
        old = "complete = complete and decision.acknowledged[record] == true",
        new = "complete = complete or decision.acknowledged[record] == true",
        model = "RemoveBeforeAcks",
    },
    {
        file = "acknowledgeTransform",
        old = "if table.find(decision.participants, record) ~= nil then",
        new = "if true then",
    },
    {
        file = "acknowledgeTransform",
        old = "decision.acknowledged[record] = true",
        new = "decision.acknowledged[record] = nil",
    },
    { file = "acknowledgeTransform", old = "return nil, false", new = "return nil, true", model = "RemoveBeforeAcks" },

    -- decide, callDecisions, finishDecision
    {
        file = "decide",
        old = "decideTransform(stored, want, participants, by, at)",
        new = 'decideTransform(stored, "committed", participants, by, at)',
        model = "LiftWithoutAbort",
    },
    { file = "decide", old = "held = seen", new = "held = want", model = "ReportFromMarker" },
    { file = "decide", old = "if not reached then", new = "if reached then" },
    { file = "callDecisions", old = "if safeRun(call) == nil then", new = "if safeRun(call) ~= nil then" },
    {
        file = "callDecisions",
        old = "for try = 1, TransactionFormat.DECISION_TRIES do",
        new = "for try = 1, 1 do",
    },
    {
        file = "finishDecision",
        old = "local complete = all",
        new = "local complete = true",
        model = "RemoveBeforeAcks",
    },
    {
        file = "finishDecision",
        old = "complete = reached and acknowledged",
        new = "complete = reached",
        model = "RemoveBeforeAcks",
    },
    { file = "finishDecision", old = "if complete then", new = "if false then" },
    { file = "finishDecision", old = "acknowledged = seen", new = "acknowledged = false" },

    -- askWrite
    { file = "askWrite", old = "pending = held.pending,", new = "pending = nil," },
    { file = "askWrite", old = "prepare = prepare,", new = "prepare = held.prepare or prepare," },

    -- isServing, outcomeOf, routeSteps
    { file = "isServing", old = "host.sessionOf(session.record) == session", new = "host.isHeld(session)" },
    {
        file = "outcomeOf",
        old = "if recorded ~= nil then recorded.outcome else nil",
        new = 'if recorded ~= nil then "applied" else nil',
    },
    { file = "outcomeOf", old = "if session ~= nil then", new = "if false then" },
    { file = "outcomeOf", old = "if place ~= nil then", new = "if false then" },
    {
        file = "routeSteps",
        old = "table.sort(routed.participants)",
        new = "table.sort(routed.participants, function(a, b) return a > b end)",
    },

    -- sweepTransaction
    {
        file = "sweepTransaction",
        old = "if zone.foreign == nil and (pending == nil or pending.id ~= id) then",
        new = "if true then",
        model = "RemoveBeforeAcks",
    },
    {
        file = "sweepTransaction",
        old = "if zone.foreign == nil and (pending == nil or pending.id ~= id) then",
        new = "if pending == nil or pending.id ~= id then",
        model = "RemoveBeforeAcks",
    },
    { file = "sweepTransaction", old = 'elseif reason == "Erased" then', new = "else", model = "RemoveBeforeAcks" },
    {
        file = "sweepTransaction",
        old = "elseif unreached ~= nil or not complete then",
        new = "elseif unreached ~= nil then",
        model = "RemoveBeforeAcks",
    },
    { file = "sweepTransaction", old = "if not decision.acknowledged[record] then", new = "if false then" },
    { file = "sweepTransaction", old = "ports.close(session)", new = "ports.zone(session, TransactionFormat.ZONE)" },
    { file = "sweepTransaction", old = "elseif decision == nil then", new = "elseif false then" },
}

return mutants
