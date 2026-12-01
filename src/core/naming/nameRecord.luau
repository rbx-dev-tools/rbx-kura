-- Where the record of an id lives: a number is a player (a user id), a string is a record of the
-- world. The one place the core turns an id into a store and a key, through `buildName` (N1). A
-- player the configuration isolates (`testers`, N4) gets the record of the override: another
-- profile under the same user id, or a fresh data version, with no code change.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local applyOverride = require("./applyOverride")
local buildName = require("./buildName")

local function nameRecord(context: NamingTypes.Context, id: number | string, isStudio: boolean): NamingTypes.Name
    if type(id) == "number" then
        local player: NamingTypes.Subject = { kind = "player", userId = id }
        local testers = context.testers
        local own = if testers ~= nil then applyOverride(context, testers[id]) else context
        return buildName(own, NamingFormat.PLAYER_KIND, player, isStudio)
    end
    local world: NamingTypes.Subject = { kind = "world", id = id }
    return buildName(context, NamingFormat.WORLD_KIND, world, isStudio)
end

return nameRecord
