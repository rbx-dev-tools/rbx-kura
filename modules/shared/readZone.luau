-- Narrows the zone of a shared kind in a player's record (design 34.5) from `unknown`: the
-- writer, the next sequence number and the intents still waiting. Nil when the record has none.
local Kura = require("./roblox_packages/Kura")
local SharedTypes = require("./SharedTypes")
local asTable = Kura.internal.asTable

local function readZone(value: unknown): SharedTypes.Zone?
    local fields = asTable(value)
    if fields == nil or type(fields.writer) ~= "string" or type(fields.next) ~= "number" then
        return nil
    end
    local intents: { [string]: SharedTypes.Intent } = {}
    local entries: { [unknown]: unknown } = asTable(fields.intents) or {}
    for seq, entry in entries do
        local intent = asTable(entry)
        if
            type(seq) == "string"
            and intent ~= nil
            and type(intent.key) == "string"
            and type(intent.operation) == "string"
            and type(intent.seen) == "number"
        then
            intents[seq] = { key = intent.key, operation = intent.operation, args = intent.args, seen = intent.seen }
        end
    end
    return { writer = fields.writer, next = fields.next, intents = intents }
end

return readZone
