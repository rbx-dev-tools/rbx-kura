-- Runs one operation, named by a string, on the memory of a session a plug-in holds a handle of,
-- and says what it moved (design 11.1): the differences of the totals, the unique items in and
-- out, the totals after. This is how a module applies the debit and the credit of a transfer.
--
-- Nothing here raises, where `apply` does: a name this build does not declare answers
-- "UnknownOperation" and an operation that throws answers "Raised", because the name and the
-- arguments may come from a record another build wrote, and the module must be able to park them.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local applySteps = require("./applySteps")

local function refused(reason: string, detail: unknown?): PlayerDataTypes.Moved
    return {
        ok = false,
        reason = reason,
        detail = detail,
        value = nil,
        deltas = {},
        uniquesIn = {},
        uniquesOut = {},
        balances = {},
    }
end

local function applyNamed(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    operation: string,
    args: unknown,
    counterpart: string?
): PlayerDataTypes.Moved
    if context.operations[operation] == nil then
        return refused("UnknownOperation")
    end
    local step: PlayerDataTypes.Step = { id = session.id, operation = operation, args = args }
    local outcome: StoreTypes.Outcome? = nil
    local results: { unknown } = {}
    local events: { PlayerDataTypes.Applied } = {}
    -- The stack is taken where the error is raised: it is gone once the call has returned.
    local problem: string? = nil
    xpcall(function()
        outcome, results, events = applySteps(context, session, { step }, counterpart, "keep", nil)
    end, function(raised: unknown)
        problem = debug.traceback(tostring(raised), 2)
    end)
    local event = events[1]
    if outcome == nil then
        return refused("Raised", problem)
    elseif not outcome.ok or event == nil then
        return refused(outcome.reason or "Refused", outcome.detail)
    end
    return {
        ok = true,
        value = results[1],
        deltas = event.deltas,
        uniquesIn = event.uniquesIn,
        uniquesOut = event.uniquesOut,
        balances = event.balances,
    }
end

return applyNamed
