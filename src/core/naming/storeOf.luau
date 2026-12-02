-- The store of a kind in a naming context (N3): the store name itself for players, the name the
-- game chose for that kind (`storeNames`), or `<storeName>.<kind>`. For the store of a player's
-- own records it is the start of the name, which `buildName` closes with the tester and the user
-- id. No check: `buildName` and `resolveContext` check the parts.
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
        elseif storeKind == NamingFormat.OWN_KIND then
            chosen = names.own
        end
    end
    return chosen or (context.storeName .. NamingFormat.SEPARATOR .. storeKind)
end

return storeOf
