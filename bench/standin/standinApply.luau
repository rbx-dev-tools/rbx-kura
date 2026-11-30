-- Runs a named operation on the memory of a session and measures what it moved, as the core's
-- `runOperation` does: the differences of the declared totals, the unique ids in and out. A
-- change that lowers a total or drops a unique id is a value exit and needs the exits open, for
-- the record and for the slice it touches.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("./StandinTypes")
local deepFreeze = require("../../src/libraries/deepFreeze")
local standinExitRefusal = require("./standinExitRefusal")
local standinMeasure = require("./standinMeasure")
local tryCall = require("../../src/modules/inbox/tryCall")

local function refused(reason: string, detail: unknown?): InboxTypes.Applied
    return { ok = false, reason = reason, detail = detail, deltas = {}, uniquesIn = {}, uniquesOut = {} }
end

local function standinApply(
    context: StandinTypes.Context,
    memory: StandinTypes.Memory,
    name: string,
    args: unknown
): InboxTypes.Applied
    local operation = context.operations[name]
    if operation == nil then
        return refused("UnknownOperation")
    elseif memory.state == "Ended" then
        return refused("NotLoaded")
    elseif memory.state == "Releasing" then
        return refused("Releasing")
    end
    local slice = context.slices[operation.slice]
    local before = memory.data[operation.slice]
    local new: unknown, result: unknown = nil, nil
    local raised = tryCall(function()
        new, result = operation.run(before, args)
    end)
    if raised ~= nil then
        return refused("Raised", raised)
    elseif new == nil then
        return refused("Refused", result)
    end

    local moved = standinMeasure(slice, before, new)
    if moved.exit then
        local closed = standinExitRefusal(context, memory, nil) or standinExitRefusal(context, memory, operation.slice)
        if closed ~= nil then
            return refused(closed)
        end
    end
    deepFreeze(new)
    memory.data[operation.slice] = new
    return { ok = true, deltas = moved.deltas, uniquesIn = moved.uniquesIn, uniquesOut = moved.uniquesOut }
end

return standinApply
