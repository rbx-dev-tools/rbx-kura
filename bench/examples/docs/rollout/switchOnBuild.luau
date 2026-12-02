-- Deploying a format change page: the admin command that switches on the pairs of the build it
-- runs. `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
local Kura = require("../../../../src")

return function(game: any, store: Kura.Store)
    --- page
    -- Run once every server of the universe runs this build, from an admin command on one of them.
    local isStudio = game:GetService("RunService"):IsStudio()
    -- The same `storeName` as your `createStore`.
    local name = Kura.buildName({ storeName = "mygame" }, "switches", nil, isStudio)
    game:GetService("DataStoreService"):GetDataStore(name.store):UpdateAsync("switches", function(old)
        -- The other switches stay as they are: this adds the pairs of this build.
        local switches: { [string]: boolean } = if type(old) == "table" then table.clone(old) else {}
        for _, pair in store.schema() do
            switches[pair.switch] = true -- "schema.inventory.serializer0.v1"
        end
        return switches
    end)
    --- end
end
