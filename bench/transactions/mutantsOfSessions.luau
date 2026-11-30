-- The mutants of what the transactions module does with the sessions of its server: step 0, the
-- coordinator, the resolution in memory, what a saved write tells, the load. See `mutants.luau`.
local TradeTypes = require("./TradeTypes")

local STEPS = 'tried = host.steps(hold.session, prepared.steps, "decided", counterpart)'
local BUSY = "elseif state.holds[session.sessionId] ~= nil or stored.pending ~= nil or stored.foreign ~= nil then"

local mutants: { TradeTypes.Mutant } = {
    -- resolveInMemory, applyDecision
    { file = "resolveInMemory", old = 'if phase == "asked" or phase == "resolved" then', new = "if false then" },
    {
        file = "resolveInMemory",
        old = "return applyDecision(state, hold, decision, false)",
        new = "return applyDecision(state, hold, decision, true)",
    },
    { file = "applyDecision", old = 'if decision == "aborted" then', new = 'if decision == "committed" then' },
    {
        file = "applyDecision",
        old = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })',
        new = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })',
    },
    { file = "applyDecision", old = 'hold.phase = "applying"', new = 'hold.phase = "decided"' },
    -- Steps that throw kill the coordinator, or leave the hold applying: the reservation is off.
    {
        file = "applyDecision",
        old = `local thrown = attempt(function()\n            {STEPS}\n        end)`,
        new = `local thrown: string? = nil\n        {STEPS}`,
    },
    {
        file = "applyDecision",
        old = '        hold.phase = "decided"\n        if tried == nil or not tried.ok then',
        new = "        if tried == nil or not tried.ok then",
    },
    -- A read-only switch stops the steps of a committed transaction.
    {
        file = "applyDecision",
        old = STEPS,
        new = 'tried = host.steps(hold.session, prepared.steps, "trial", counterpart)',
    },
    { file = "applyDecision", old = "if tried == nil or not tried.ok then", new = "if false then" },
    {
        file = "applyDecision",
        old = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })',
        new = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })',
    },
    {
        file = "applyDecision",
        old = "if first and not TransactionFormat.TRANSIENT_REASONS[reason] then",
        new = "if false then",
    },

    -- settleSave
    {
        file = "settleSave",
        old = 'if outcome ~= "Saved" then',
        new = "if false then",
        model = "CommitBeforeAllPrepared",
    },
    -- A save that answered without writing is believed about what its snapshot asked for.
    { file = "settleSave", old = "if save.written then", new = "if true then", model = "ReportFromMarker" },
    {
        file = "settleSave",
        old = "held = mergeTransaction(held, save.memory[zone], state.limits.outcomesKept)",
        new = "held = mergeTransaction(nil, save.memory[zone], state.limits.outcomesKept)",
    },
    { file = "settleSave", old = "if host.isHeld(session) then", new = "if false then" },
    {
        file = "settleSave",
        old = "if resolve ~= nil and key.resolved[resolve.id] ~= nil then",
        new = "if resolve ~= nil then",
    },
    {
        file = "settleSave",
        old = "if resolve ~= nil and key.resolved[resolve.id] ~= nil then",
        new = "if false then",
    },
    { file = "settleSave", old = "            prepare = nil", new = "            prepare = prepare" },
    {
        file = "settleSave",
        old = 'hold.phase, hold.found = "resolved", recorded.outcome',
        new = 'hold.phase, hold.found = "resolved", "applied"',
    },
    {
        file = "settleSave",
        old = '        hold.phase, hold.found = "resolved", recorded.outcome\n        state.holds[session.sessionId] = nil',
        new = '        hold.phase, hold.found = "resolved", recorded.outcome',
    },
    { file = "settleSave", old = "if run ~= nil and run.finished then", new = "if false then" },
    {
        file = "settleSave",
        old = 'elseif run ~= nil and hold.phase == "decided" and isServing(state, session) then',
        new = "elseif false then",
    },
    {
        file = "settleSave",
        old = 'if hold.phase == "asked" and hold.decision == "committed" and recorded.outcome ~= "applied" then',
        new = "if false then",
    },

    -- prepareParticipant, resolveParticipant
    {
        file = "prepareParticipant",
        old = 'if host.save(session) ~= "Saved" then',
        new = 'if host.save(session) == "NotOwned" then',
    },
    {
        file = "prepareParticipant",
        old = "return pending ~= nil and pending.id == hold.prepared.id",
        new = "return true",
    },
    { file = "prepareParticipant", old = 'hold.phase = "prepared"', new = 'hold.phase = "reserved"' },
    { file = "prepareParticipant", old = "if not isServing(state, session) then", new = "if false then" },
    {
        file = "resolveParticipant",
        old = 'if hold.phase == "resolved" or not isServing(state, hold.session) then',
        new = 'if hold.phase == "resolved" then',
    },

    -- commitRefusal, awaitDecision
    { file = "commitRefusal", old = "if host.closing() then", new = "if false then" },
    {
        file = "commitRefusal",
        old = "elseif host.services.clocks.clock() - startedAt >= state.limits.abortSeconds then",
        new = "elseif false then",
    },
    { file = "commitRefusal", old = "if not isServing(state, hold.session) then", new = "if false then" },
    { file = "commitRefusal", old = "elseif not host.exitsOpen(hold.session) then", new = "elseif false then" },
    { file = "commitRefusal", old = "if closed ~= nil then", new = "if false then" },
    { file = "awaitDecision", old = "if not run.reported then", new = "if false then" },
    { file = "awaitDecision", old = "if not held then", new = "if false then" },
    {
        file = "awaitDecision",
        old = 'if want == "committed" and commitRefusal(state, run, startedAt) ~= nil then',
        new = "if false then",
    },

    -- runTransaction
    {
        file = "runTransaction",
        old = 'want, why = "aborted", "PrepareFailed"',
        new = 'want, why = "committed", "PrepareFailed"',
        model = "CommitBeforeAllPrepared",
    },
    { file = "runTransaction", old = "        if why ~= nil then", new = "        if false then" },
    {
        file = "runTransaction",
        old = 'hold.phase, hold.found = "resolved", "aborted"',
        new = 'hold.phase, hold.found = "resolved", "applied"',
    },
    {
        file = "runTransaction",
        old = 'if hold.phase == "reserved" and decision == "aborted" then',
        new = 'if decision == "aborted" then',
    },
    { file = "runTransaction", old = "elseif isServing(state, hold.session) then", new = "elseif false then" },
    { file = "runTransaction", old = "if applied == #run.holds then", new = "if applied > 0 then" },
    { file = "runTransaction", old = "elseif aborted == #run.holds then", new = "elseif aborted > 0 then" },
    {
        file = "runTransaction",
        old = "finishDecision(state, run.id, cleaned, #cleaned == #run.holds)",
        new = "finishDecision(state, run.id, cleaned, true)",
        model = "RemoveBeforeAcks",
    },
    { file = "runTransaction", old = "run.finished = true", new = "run.finished = false" },
    { file = "runTransaction", old = "    state.active -= 1\nend", new = "end" },
    {
        file = "runTransaction",
        old = "local found = hold.found",
        new = 'local found: TransactionTypes.Outcome? = if decision == "committed" then "applied" else "aborted"',
        model = "ReportFromMarker",
    },

    -- startTransaction
    { file = "startTransaction", old = "if host.closing() then", new = "if false then" },
    {
        file = "startTransaction",
        old = "#grouped.participants > state.limits.maxParticipants then",
        new = "false then",
    },
    { file = "startTransaction", old = "if closed ~= nil then", new = "if false then" },
    { file = "startTransaction", old = "elseif not host.exitsOpen(session) then", new = "elseif false then" },
    { file = "startTransaction", old = BUSY, new = "elseif stored.pending ~= nil or stored.foreign ~= nil then" },
    {
        file = "startTransaction",
        old = BUSY,
        new = "elseif state.holds[session.sessionId] ~= nil or stored.foreign ~= nil then",
    },
    {
        file = "startTransaction",
        old = BUSY,
        new = "elseif state.holds[session.sessionId] ~= nil or stored.pending ~= nil then",
    },
    { file = "startTransaction", old = "if not tried.ok then", new = "if false then" },
    {
        file = "startTransaction",
        old = 'host.steps(session, grouped.steps[record], "trial", nil)',
        new = 'host.steps(session, grouped.steps[record], "decided", nil)',
    },
    {
        file = "startTransaction",
        old = "state.holds[session.sessionId] = hold",
        new = "state.holds[session.sessionId] = nil",
    },
    { file = "startTransaction", old = "slices = slices[index],", new = "slices = {}," },
    { file = "startTransaction", old = "state.active += 1", new = "state.active += 0" },

    -- resolveLoad
    {
        file = "resolveLoad",
        old = 'decide(state, prepared.id, "aborted", prepared.participants)',
        new = '"aborted"',
        model = "LiftWithoutAbort",
    },
    {
        file = "resolveLoad",
        old = 'decide(state, prepared.id, "aborted", prepared.participants)',
        new = 'decide(state, prepared.id, "committed", prepared.participants)',
    },
    {
        file = "resolveLoad",
        old = '        services.report.count("transactions.loadUndecided", 1)\n        return false',
        new = '        services.report.count("transactions.loadUndecided", 1)\n        return true',
    },
    -- A record with a pending state nobody here can read is served.
    { file = "resolveLoad", old = "if stored.foreign ~= nil then", new = "if false then", model = "LiftWithoutAbort" },
    {
        file = "resolveLoad",
        old = 'if not resolved and host.save(session) == "Saved" and host.isHeld(session) then',
        new = "if false then",
    },
    {
        file = "resolveLoad",
        old = 'if not resolved and host.save(session) == "Saved" and host.isHeld(session) then',
        new = 'if not resolved and host.save(session) == "Saved" then',
    },
    { file = "resolveLoad", old = 'if outcome ~= "Saved" or hold.found == nil then', new = "if false then" },
    {
        file = "resolveLoad",
        old = "finishDecision(state, prepared.id, { session.record }, false)",
        new = "finishDecision(state, prepared.id, { session.record }, true)",
        model = "RemoveBeforeAcks",
    },
    {
        file = "resolveLoad",
        old = "state.holds[session.sessionId] = hold",
        new = "state.holds[session.sessionId] = nil",
    },

    -- createTransactions
    { file = "createTransactions", old = "if not host.supports(hook) then", new = "if false then" },
    {
        file = "createTransactions",
        old = 'if hold == nil or hold.phase == "applying" then',
        new = "if hold == nil then",
    },
    {
        file = "createTransactions",
        old = "return slice == nil or table.find(hold.prepared.slices, slice) ~= nil",
        new = "return true",
    },
    -- Ordinary game code changes a reserved slice, and a committed step then refuses.
    {
        file = "createTransactions",
        old = 'return if reserved(session, slice) then "Busy" else nil',
        new = "return nil",
    },
    {
        file = "createTransactions",
        old = "        state.holds[session.sessionId] = nil\n    end)",
        new = "    end)",
    },
    {
        file = "createTransactions",
        old = "while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do",
        new = "while false do",
    },
    {
        file = "createTransactions",
        old = "while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do",
        new = "while waited < TransactionFormat.CLOSE_SECONDS do",
    },
    {
        file = "createTransactions",
        old = "return mergeTransaction(stored, memory, state.limits.outcomesKept)",
        new = "return mergeTransaction(memory, memory, state.limits.outcomesKept)",
    },
}

return mutants
