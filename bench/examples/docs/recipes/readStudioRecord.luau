-- Recipes page: the command-bar script that reads one record of the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    -- A place file opened from disk has no universe: give the session the ids of your experience.
    game:SetUniverseId(1234567890)
    game:SetPlaceId(1234567890)

    -- Your `storeName`, and the key of the player: `u` then the user id (`store.nameOf(userId)`).
    local storeName, key = "mygame", "u1234567890"
    local record = game:GetService("DataStoreService"):GetDataStore(storeName):GetAsync(key)
    -- { format = 2, data = { coins = ..., ... }, meta = { owner = ..., ... } }, or nil
    print(storeName, key, game:GetService("HttpService"):JSONEncode(record))
    --- end
end
