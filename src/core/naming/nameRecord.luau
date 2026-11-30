-- Where the record of an id lives: a number is a player (a user id), a string is a record of the
-- world. The one place the core turns an id into a store and a key, through `buildName` (N1).
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")

local function nameRecord(context: NamingTypes.Context, id: number | string, isStudio: boolean): NamingTypes.Name
    if type(id) == "number" then
        local player: NamingTypes.Subject = { kind = "player", userId = id }
        return buildName(context, NamingFormat.PLAYER_KIND, player, isStudio)
    end
    local world: NamingTypes.Subject = { kind = "world", id = id }
    return buildName(context, NamingFormat.WORLD_KIND, world, isStudio)
end

return nameRecord
