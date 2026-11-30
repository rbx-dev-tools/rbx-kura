-- The smallest game the specs of the core need: one instance on one server of a simulated world,
-- with a slice of coins that are value, an operation that earns and one that spends.
local PlayerDataTypes = require("../PlayerDataTypes")
local TestingTypes = require("./TestingTypes")
local createPlayerData = require("../core/store/createPlayerData")

export type Coins = { balance: number }

export type CoinsGame = {
    playerData: PlayerDataTypes.PlayerData,
    coins: PlayerDataTypes.Slice<Coins>,
    earn: PlayerDataTypes.Operation<number, number>,
    spend: PlayerDataTypes.Operation<number, number>,
    -- The balance in memory, or nil when no session is held.
    balance: (id: PlayerDataTypes.Id) -> number?,
    -- Starts a load in its own thread, since a load that has to wait yields. Returns the function
    -- that gives its result, nil while it is still running.
    startLoad: (id: PlayerDataTypes.Id) -> () -> PlayerDataTypes.Result<PlayerDataTypes.Session>?,
}

local function createCoinsGame(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    freshReadBeforeWrite: boolean?
): CoinsGame
    local services = world.server(jobId)
    local playerData = createPlayerData(services, {
        game = "spec",
        dataVersion = 1,
        environment = "test",
        freshReadBeforeWrite = freshReadBeforeWrite,
    })
    local empty: Coins = { balance = 0 }
    local coins = playerData.slice({
        key = "coins",
        default = empty,
        totals = {
            coins = function(data: Coins): number
                return data.balance
            end,
        },
    })
    local earn = playerData.operation({
        name = "Coins.earn",
        slice = coins,
        run = function(data: Coins, amount: number): (Coins?, number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local spend = playerData.operation({
        name = "Coins.spend",
        slice = coins,
        run = function(data: Coins, amount: number): (Coins?, number)
            if data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    return {
        playerData = playerData,
        coins = coins,
        earn = earn,
        spend = spend,
        balance = function(id: PlayerDataTypes.Id): number?
            local held = playerData.read(id, coins)
            return if held then held.balance else nil
        end,
        startLoad = function(id: PlayerDataTypes.Id): () -> PlayerDataTypes.Result<PlayerDataTypes.Session>?
            local result: { value: PlayerDataTypes.Result<PlayerDataTypes.Session>? } = {}
            services.tasks.spawn(function()
                result.value = playerData.loadAsync(id)
            end)
            return function(): PlayerDataTypes.Result<PlayerDataTypes.Session>?
                return result.value
            end
        end,
    }
end

return createCoinsGame
