-- Every player with a record in a world (N8): the members of the world record this server holds,
-- with no request, sorted by user id. Empty when the world is not held here. A member is written
-- before the player's record exists, so a player with a record is never missing; one "creating"
-- may have no record yet, or never (a creation that stopped), until the world's next load drops
-- it (`completeMembers`).
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local readMembers = require("./readMembers")

local function listMembers(context: SessionTypes.Context, worldId: string): { RecordsTypes.Member }
    local world = context.held[worldId]
    if world == nil then
        return {}
    end
    local list: { RecordsTypes.Member } = {}
    for text, entry in readMembers(world.zones[RecordsFormat.MEMBERS_ZONE]) do
        local userId = tonumber(text)
        if userId ~= nil then
            table.insert(list, { userId = userId, state = entry.state })
        end
    end
    table.sort(list, function(a: RecordsTypes.Member, b: RecordsTypes.Member): boolean
        return a.userId < b.userId
    end)
    return list
end

return listMembers
