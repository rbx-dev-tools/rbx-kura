-- Audit and switches page: the command-bar script that turns a feature off in the Studio stores.
-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(game: any)
    --- page
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

    local name =
        PlayerData.buildName({ game = "mygame", environment = "studio", dataVersion = 1 }, "switches", nil, true)
    -- The whole value is replaced: write every switch that must not take its default.
    game:GetService("DataStoreService"):GetDataStore(name.store):SetAsync("switches", {
        shop = false, -- every purchase now answers NotProcessedYet
        gifts = true,
        trades = true,
    })
    --- end
end
