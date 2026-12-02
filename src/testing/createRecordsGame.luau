-- A game with several records per player (N7, N8), for the specs of the core: profiles with
-- coins, save slots with a build, and member records with a plot score, on one server of a
-- simulated world. Worlds hold a chest of coins, as a profile does.
local PlayerDataTypes = require("../PlayerDataTypes")
local TestingTypes = require("./TestingTypes")
local asTable = require("../libraries/asTable")
local createPlayerData = require("../core/store/createPlayerData")

local function createRecordsGame(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    kinds: TestingTypes.RecordsKinds?
): TestingTypes.RecordsGame
    local services = world.server(jobId)
    local playerData = createPlayerData({
        services = services,
        game = "spec",
        dataVersion = 1,
        environment = "test",
        kinds = kinds or { slot = { maxSlots = 2 }, member = {} },
    })
    local coins = playerData.slice<<TestingTypes.RecordsCoins>>({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data)
        return data.balance
    end)
    local build =
        playerData.slice<<TestingTypes.RecordsBuild>>({ key = "build", default = { blocks = 0 }, kind = "slot" })
    local plot =
        playerData.slice<<TestingTypes.RecordsPlot>>({ key = "plot", default = { score = 0 }, kind = "member" })

    local function storedKey(id: PlayerDataTypes.Id): unknown
        local name = playerData.nameOf(id)
        return world.stored(name.store, name.key)
    end

    return {
        playerData = playerData,
        coins = coins,
        build = build,
        plot = plot,
        slot = function(userId: number, slot: string): PlayerDataTypes.Id
            return playerData.idOf({ kind = "slot", userId = userId, slot = slot })
        end,
        member = function(userId: number, worldId: string): PlayerDataTypes.Id
            return playerData.idOf({ kind = "member", userId = userId, world = worldId })
        end,
        start = function<R>(call: () -> R): () -> R?
            local done = false
            local result: R? = nil
            services.tasks.spawn(function()
                result = call()
                done = true
            end)
            return function(): R?
                return if done then result else nil
            end
        end,
        storedZone = function(id: PlayerDataTypes.Id, zone: string): unknown
            local record = asTable(storedKey(id))
            local meta = if record ~= nil then asTable(record.meta) else nil
            return if meta ~= nil then meta[zone] else nil
        end,
        storedKey = storedKey,
    }
end

return createRecordsGame
