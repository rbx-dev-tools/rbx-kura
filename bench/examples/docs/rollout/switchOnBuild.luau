-- Deploying a format change page: the admin command that switches on the pairs of the build it
-- runs. `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
local PlayerData = require("../../../../src")

return function(game: any, playerData: PlayerData.PlayerData)
    --- page
    -- Run once every server of the universe runs this build, from an admin command on one of them.
    local isStudio = game:GetService("RunService"):IsStudio()
    local environment: "studio" | "production" = if isStudio then "studio" else "production"
    local name =
        PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
    game:GetService("DataStoreService"):GetDataStore(name.store):UpdateAsync("switches", function(old)
        -- The other switches stay as they are: this adds the pairs of this build.
        local switches: { [string]: boolean } = if type(old) == "table" then table.clone(old) else {}
        for _, pair in playerData.schema() do
            switches[pair.switch] = true -- "schema.inventory.codec0.v1"
        end
        return switches
    end)
    --- end
end
