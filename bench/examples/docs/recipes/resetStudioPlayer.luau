-- Recipes page: the command-bar script that resets one player of the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)

    -- The same `storeName` as your `createStore` in Studio. The last argument says "this is
    -- Studio", which lets the negative ids of a local playtest name a key.
    local name = Kura.buildName(
        { storeName = "mygame-studio" },
        "player",
        { kind = "player", userId = 1234567890 },
        true
    )
    game:GetService("DataStoreService"):GetDataStore(name.store):RemoveAsync(name.key)
    print("reset", name.store, name.key)
    --- end
end
