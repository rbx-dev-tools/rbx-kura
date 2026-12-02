-- Recipes page: the command-bar script that resets one player of the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Kura)

    -- The same `game` and `dataVersion` as your `createStore`. The last argument says "this
    -- is Studio", so a name of the production stores raises instead of being used.
    local name = Kura.buildName(
        { game = "mygame", environment = "studio", dataVersion = 1 },
        "player",
        { kind = "player", userId = 1234567890 },
        true
    )
    game:GetService("DataStoreService"):GetDataStore(name.store):RemoveAsync(name.key)
    print("reset", name.store, name.key)
    --- end
end
