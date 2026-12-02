-- Recipes page: the command-bar script that reads one record of the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Kura)

    -- A place file opened from disk has no universe: give the session the ids of your experience.
    game:SetUniverseId(1234567890)
    game:SetPlaceId(1234567890)

    local name = Kura.buildName(
        { game = "mygame", environment = "studio", dataVersion = 1 },
        "player",
        { kind = "player", userId = 1234567890 },
        true
    )
    local record = game:GetService("DataStoreService"):GetDataStore(name.store):GetAsync(name.key)
    -- { format = 2, data = { coins = ..., ... }, meta = { owner = ..., ... } }, or nil
    print(name.store, name.key, game:GetService("HttpService"):JSONEncode(record))
    --- end
end
