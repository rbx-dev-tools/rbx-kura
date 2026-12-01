-- Where the record of an id lives: a number is a player (a user id), a plain string a record of
-- the world, and a slot or a member record (`idOf`) a key of its player's own store (N7). The one
-- place the core turns an id into a store and a key, through `buildName` (N1). A player the
-- configuration isolates (`testers`, N4) gets the records of the override: another profile under
-- the same user id, or a fresh data version, with no code change; the same holds for their slots
-- and member records.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local applyOverride = require("./applyOverride")
local buildName = require("./buildName")
local ownerOf = require("./ownerOf")
local subjectOf = require("./subjectOf")

local function nameRecord(context: NamingTypes.Context, id: number | string, isStudio: boolean): NamingTypes.Name
    local testers = context.testers
    if type(id) == "number" then
        local player: NamingTypes.Subject = { kind = "player", userId = id }
        local own = if testers ~= nil then applyOverride(context, testers[id]) else context
        return buildName(own, NamingFormat.PLAYER_KIND, player, isStudio)
    end
    if string.find(id, NamingFormat.RECORD_SEPARATOR, 1, true) == nil then
        local world: NamingTypes.Subject = { kind = "world", id = id }
        return buildName(context, NamingFormat.WORLD_KIND, world, isStudio)
    end
    local subject = subjectOf(id)
    local userId = ownerOf(subject)
    if subject ~= nil and userId ~= nil and subject.kind ~= "player" then
        local own = if testers ~= nil then applyOverride(context, testers[userId]) else context
        return buildName(own, NamingFormat.OWN_KIND, subject, isStudio)
    end
    error(`"{id}" is not the id of a record: a slot or a member record is named with idOf`, 0)
end

return nameRecord
