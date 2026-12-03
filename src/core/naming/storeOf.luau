-- The store of a kind in a naming context (N3): the store name itself for players, the name the
-- game chose for that kind (`storeNames`), or `<storeName>.<kind>`. No check: `buildName` and
-- `resolveContext` check the parts.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function storeOf(context: NamingTypes.Context, storeKind: string): string
    if storeKind == NamingFormat.PLAYER_KIND then
        return context.storeName
    end
    local names = context.names
    local chosen: string? = nil
    if names ~= nil then
        if storeKind == NamingFormat.WORLD_KIND then
            chosen = names.world
        elseif storeKind == NamingFormat.QUARANTINE_KIND then
            chosen = names.quarantine
        end
    end
    return chosen or (context.storeName .. NamingFormat.SEPARATOR .. storeKind)
end

return storeOf
