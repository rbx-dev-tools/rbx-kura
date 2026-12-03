-- The writes of one trade (design 36.9), measured on the memory world: one player and `instances
-- - 1` other stores of one server, one participant record in each, and `items` items that leave
-- the player for the other stores in turn, all in one call. A store that gets no item gets a token,
-- so that every trade has `instances` participants. Returns the calls by store and their total.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local countStoreCalls = require("./countStoreCalls")
local createItemStore = require("./createItemStore")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createTransactions = require("../../modules/transactions/createTransactions")

local USER = 1234567890

local function measureTradeCost(instances: number, items: number): (TradeTypes.CallCounts, number)
    local world = createMemoryWorld()
    local services, counts = countStoreCalls(world.server("job"))
    local players = createItemStore(services, "Players")
    local others: { TradeTypes.ItemStore } = {}
    local stores: { KuraTypes.Store } = {}
    for index = 2, instances do
        local other = createItemStore(services, `Store{index}`)
        table.insert(others, other)
        table.insert(stores, other.store)
    end
    local transactions = createTransactions(players.store, { instances = stores })
    assert(players.store.loadAsync(USER).ok, "the player loads")
    for index, other in others do
        assert(other.store.loadAsync(`r{index}`).ok, "a record of another store loads")
    end
    local steps: { KuraTypes.OperationStep } = {}
    for n = 1, items do
        local item = `item{n}`
        assert(players.store.apply(USER, players.put, item).ok, "the player gets an item")
        if #others > 0 then
            local to = (n - 1) % #others + 1
            table.insert(steps, transactions.step(USER, players.take, item))
            table.insert(steps, transactions.step(`r{to}`, others[to].put, item))
        end
    end
    for index = items + 1, #others do
        table.insert(steps, transactions.step(`r{index}`, others[index].put, `token{index}`))
    end
    table.clear(counts)
    local moved = transactions.transact(steps)
    world.advance(1)
    assert(moved.status() == "done", "the trade is applied")
    local total = 0
    for _, calls in counts do
        for _, count in calls do
            total += count
        end
    end
    return table.clone(counts), total
end

return measureTradeCost
