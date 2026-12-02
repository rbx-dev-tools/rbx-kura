-- The key patterns a game declares for Roblox's automatic erasure (N6, X5): for each store name of
-- players the game has used (`storeName` in every environment it ever ran with), the key
-- `u{UserId}`. A record is the only key that holds one player's data: deposits and transfers go
-- into the target's record, and the decision key of a transaction holds no game data (T2), so it
-- has no pattern and the webhook path of X5 looks for it. Pure. Raises on a store name that holds
-- a character a store name cannot.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function erasurePatterns(storeNames: { string }): { NamingTypes.Name }
    local stores: { string } = {}
    for _, store in storeNames do
        if string.match(store, NamingFormat.PART_PATTERN) == nil then
            error(`the store name "{store}" may only hold letters, digits, underscores and dashes`, 0)
        end
        if table.find(stores, store) == nil then
            table.insert(stores, store)
        end
    end
    table.sort(stores)
    local patterns: { NamingTypes.Name } = {}
    for _, store in stores do
        table.insert(patterns, { store = store, key = NamingFormat.PLAYER_PREFIX .. NamingFormat.USER_ID_TOKEN })
    end
    return patterns
end

return erasurePatterns
