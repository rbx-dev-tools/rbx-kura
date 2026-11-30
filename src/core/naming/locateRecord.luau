-- Where the record named "<kind>/<key>" is stored, in the stores of this server's context: the
-- inverse of `recordName`. Nil for a name this game cannot place: another kind than a player or
-- a world record, or a key `buildName` could not have made.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local parseName = require("./parseName")

local function locateRecord(context: NamingTypes.Context, record: string, isStudio: boolean): NamingTypes.Name?
    local cut = string.find(record, NamingFormat.RECORD_SEPARATOR, 1, true)
    if cut == nil then
        return nil
    end
    local kind, key = string.sub(record, 1, cut - 1), string.sub(record, cut + 1)
    if kind ~= NamingFormat.PLAYER_KIND and kind ~= NamingFormat.WORLD_KIND then
        return nil
    end
    local name: NamingTypes.Name = { store = buildName(context, kind, nil, isStudio).store, key = key }
    local _, _, subject = parseName(name)
    if subject == nil or subject.kind ~= kind then
        return nil
    end
    return name
end

return locateRecord
