-- Narrows what a shared key holds to its stored form (design 34.3), or says it is not one: nil and
-- nil for a key that holds nothing, nil and what is wrong for a value that is not a shared record (a
-- key of another mode, a value written by hand).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local asTable = require("../../libraries/asTable")

-- The reasons the transform refuses an operation with (`runShared`); any other text reads as
-- `Refused`, the reason of an operation that returned nil.
local function reasonOf(text: unknown): PlayerDataTypes.Reason
    if text == "Invalid" then
        return "Invalid"
    elseif text == "TooLarge" then
        return "TooLarge"
    elseif text == "Raised" then
        return "Raised"
    elseif text == "Yielded" then
        return "Yielded"
    elseif text == "UnknownOperation" then
        return "UnknownOperation"
    end
    return "Refused"
end

local function readLog(value: unknown): SharedTypes.WriterLog?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local seq, at = fields.seq, fields.at
    if type(seq) ~= "number" or type(at) ~= "number" then
        return nil
    end
    local refused: { [string]: SharedTypes.Refusal } = {}
    local refusals: { [unknown]: unknown } = asTable(fields.refused) or {}
    for key, refusal in refusals do
        local entry = asTable(refusal)
        if type(key) == "string" and entry ~= nil then
            refused[key] = { reason = reasonOf(entry.reason), detail = entry.detail }
        end
    end
    return { seq = seq, at = at, refused = refused }
end

local function readSharedKey(value: unknown): (SharedTypes.Stored?, string?)
    if value == nil then
        return nil, nil
    end
    local fields = asTable(value)
    if fields == nil or fields.shared ~= SharedFormat.FORMAT then
        return nil, "the key does not hold a shared record"
    end
    local version, floor = fields.version, fields.floor
    if type(version) ~= "number" or type(floor) ~= "number" then
        return nil, "the key does not hold a shared record"
    end
    local writers: { [string]: SharedTypes.WriterLog } = {}
    local logs: { [unknown]: unknown } = asTable(fields.writers) or {}
    for writer, entry in logs do
        local log = readLog(entry)
        if type(writer) == "string" and log ~= nil then
            writers[writer] = log
        end
    end
    return {
        shared = SharedFormat.FORMAT,
        version = version,
        data = fields.data,
        writers = writers,
        floor = floor,
        erased = if fields.erased == true then true else nil,
    },
        nil
end

return readSharedKey
