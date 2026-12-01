-- The slot and member records of a player, from the index of the profile this server holds (N8):
-- no request. Each with its id, its subject and its state, in the order they were created. Empty
-- when the profile is not held here.
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local idOf = require("../naming/idOf")
local parseOwnKey = require("../naming/parseOwnKey")
local readIndex = require("./readIndex")

local function listRecords(context: SessionTypes.Context, userId: number): { RecordsTypes.Listed }
    local profile = context.held[userId]
    if profile == nil then
        return {}
    end
    local orders: { [string]: number } = {}
    local listed: { RecordsTypes.Listed } = {}
    for key, entry in readIndex(profile.zones[RecordsFormat.INDEX_ZONE]) do
        local subject = parseOwnKey(key, userId)
        local id = if subject ~= nil then idOf(subject) else nil
        if subject ~= nil and type(id) == "string" then
            orders[id] = entry.order
            table.insert(listed, { id = id, subject = subject, state = entry.state })
        end
    end
    table.sort(listed, function(a: RecordsTypes.Listed, b: RecordsTypes.Listed): boolean
        return orders[a.id] < orders[b.id]
    end)
    return listed
end

return listRecords
