-- The name a record goes by between records, "<kind>/<key>": what a transfer writes as its source
-- and its target, and what an `applied` event names (design 4.1). It holds no store name, so it reads
-- the same in every environment; `locateRecord` is its inverse. A slot or a member record goes by
-- its id (`idOf`), which already has that shape and names its player (N7).
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local nameRecord = require("./nameRecord")

local function recordName(context: NamingTypes.Context, id: number | string, isStudio: boolean): string
    local name = nameRecord(context, id, isStudio)
    if type(id) == "string" and string.find(id, NamingFormat.RECORD_SEPARATOR, 1, true) ~= nil then
        return id
    end
    local kind = if type(id) == "number" then NamingFormat.PLAYER_KIND else NamingFormat.WORLD_KIND
    return kind .. NamingFormat.RECORD_SEPARATOR .. name.key
end

return recordName
