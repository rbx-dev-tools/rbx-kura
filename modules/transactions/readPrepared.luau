-- Narrows a stored value of unknown shape to the future state of a participant, or nil. Nothing
-- here assumes the value was written by this build. `by` is not stored (design 38.3): it is the
-- id up to its last `TransactionFormat.ID_SEPARATOR`, the empty string for an id with none; a
-- stored `by` is not read.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local decodeArgs = require("./decodeArgs")
local asTable = Kura.internal.asTable

local function readStrings(value: unknown): { string }?
    local listed = asTable(value)
    if listed == nil then
        return nil
    end
    local strings: { string } = {}
    for _, one in listed do
        if type(one) ~= "string" then
            return nil
        end
        table.insert(strings, one)
    end
    return strings
end

local function readPrepared(value: unknown): TransactionTypes.Prepared?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local id, at = fields.id, fields.at
    local participants, slices = readStrings(fields.participants), readStrings(fields.slices)
    local listed = asTable(fields.steps)
    if type(id) ~= "string" or participants == nil or slices == nil or listed == nil then
        return nil
    end
    local steps: { Kura.NamedStep } = {}
    for _, one in listed do
        local step = asTable(one)
        local operation = if step ~= nil then step.operation else nil
        if step == nil or type(operation) ~= "string" then
            return nil
        end
        table.insert(steps, { operation = operation, args = decodeArgs(step.args) })
    end
    return {
        id = id,
        participants = participants,
        steps = steps,
        slices = slices,
        by = string.match(id, "^(.*)%.") or "",
        at = if type(at) == "number" then at else 0,
    }
end

return readPrepared
