-- Trades page: the decision store a game gives to the transactions module, over a data store.
-- `game` and `Instance` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(game: any, Instance: any)
    --- page
    local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

    local isStudio: boolean = game:GetService("RunService"):IsStudio()
    local environment: "studio" | "production" = if isStudio then "studio" else "production"
    -- A store of its own, named per environment, so Studio never writes a production decision.
    local name = PlayerData.buildName(
        { game = "mygame", environment = environment, dataVersion = 1 },
        "decisions",
        nil,
        isStudio
    )
    local store = game:GetService("DataStoreService"):GetDataStore(name.store)
    local uncached = Instance.new("DataStoreGetOptions")
    uncached.UseCache = false

    -- Every call yields and may raise, as the service does.
    return {
        -- A transform that returns nil writes nothing.
        update = function(id: string, transform: (stored: unknown) -> unknown)
            store:UpdateAsync(id, function(stored: unknown)
                return transform(stored)
            end)
        end,
        remove = function(id: string)
            store:RemoveAsync(id)
        end,
        -- What the service holds now, never a cached value.
        read = function(id: string): unknown
            return (store:GetAsync(id, uncached))
        end,
    }
    --- end
end
