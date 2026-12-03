-- Recipes page: the command-bar script that resets one player of the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    -- The same `storeName` as your `createStore` in Studio, and the key of the player: `u` then
    -- the user id (`store.nameOf(userId)` gives both), `u-1` for the first test player of a
    -- local playtest.
    local storeName, key = "mygame-studio", "u1234567890"
    game:GetService("DataStoreService"):GetDataStore(storeName):RemoveAsync(key)
    print("reset", storeName, key)
    --- end
end
