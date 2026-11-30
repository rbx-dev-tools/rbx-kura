-- Runs a named operation on the memory of a session and measures what it moved, as the core's
-- `runOperation` does: the differences of the declared totals, the unique ids in and out. A
-- change that lowers a total or drops a unique id is a value exit and needs the exits open.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("./StandinTypes")
local deepFreeze = require("../../src/libraries/deepFreeze")
local standinExitsOpen = require("./standinExitsOpen")
local tryCall = require("../../src/modules/inbox/tryCall")

local function refused(reason: string, detail: unknown?): InboxTypes.Applied
    return { ok = false, reason = reason, detail = detail, deltas = {}, uniquesIn = {}, uniquesOut = {} }
end

local function measure(
    slice: StandinTypes.SliceDefinition,
    data: unknown
): ({ [string]: number }, { [string]: boolean })
    local totals: { [string]: number } = {}
    local declared: { [string]: (data: unknown) -> number } = slice.totals or {}
    for name, total in declared do
        totals[name] = total(data)
    end
    local uniques: { [string]: boolean } = {}
    local list = slice.uniques
    if list ~= nil then
        for id, held in list(data) do
            if held then
                uniques[id] = true
            end
        end
    end
    return totals, uniques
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

    local totalsBefore, uniquesBefore = measure(slice, before)
    local totalsAfter, uniquesAfter = measure(slice, new)
    local deltas: { [string]: number } = {}
    local exit = false
    for total, amount in totalsAfter do
        local moved = amount - (totalsBefore[total] or 0)
        if moved ~= 0 then
            deltas[total] = moved
            exit = exit or moved < 0
        end
    end
    local uniquesIn: { string }, uniquesOut: { string } = {}, {}
    for id in uniquesAfter do
        if not uniquesBefore[id] then
            table.insert(uniquesIn, id)
        end
    end
    for id in uniquesBefore do
        if not uniquesAfter[id] then
            table.insert(uniquesOut, id)
        end
    end
    table.sort(uniquesIn)
    table.sort(uniquesOut)
    if (exit or #uniquesOut > 0) and not standinExitsOpen(context, memory) then
        return refused("Frozen")
    end
    deepFreeze(new)
    memory.data[operation.slice] = new
    return { ok = true, deltas = deltas, uniquesIn = uniquesIn, uniquesOut = uniquesOut }
end

return standinApply
