-- The smallest game the specs of the core need: one instance on one server of a simulated world,
-- with a slice of coins that are value, an operation that earns and one that spends.
local KuraTypes = require("../KuraTypes")
local TestingTypes = require("./TestingTypes")
local createStore = require("../core/store/createStore")

export type Coins = { balance: number }

export type CoinsGame = {
    store: KuraTypes.Store,
    coins: KuraTypes.Slice<Coins>,
    earn: KuraTypes.Operation<number, number>,
    spend: KuraTypes.Operation<number, number>,
    -- The balance in memory, or nil when no session is held.
    balance: (id: KuraTypes.Id) -> number?,
    -- Starts a load in its own thread, since a load that has to wait yields. Returns the function
    -- that gives its result, nil while it is still running.
    startLoad: (id: KuraTypes.Id) -> () -> KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>?,
}

local function createCoinsGame(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    -- The renewal period of the instance (option `renewSeconds`), the default when nil.
    renewSeconds: number?
): CoinsGame
    local services = world.server(jobId)
    local store = createStore({
        services = services,
        storeName = "spec",
        renewSeconds = renewSeconds,
    })
    local empty: Coins = { balance = 0 }
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = empty,
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, amount: number): (Coins?, number)
            if data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    return {
        store = store,
        coins = coins,
        earn = earn,
        spend = spend,
        balance = function(id: KuraTypes.Id): number?
            local held = store.read(id, coins)
            return if held then held.balance else nil
        end,
        startLoad = function(id: KuraTypes.Id): () -> KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>?
            local result: { value: KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>? } = {}
            services.tasks.spawn(function()
                result.value = store.loadAsync(id)
            end)
            return function(): KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>?
                return result.value
            end
        end,
    }
end

return createCoinsGame
