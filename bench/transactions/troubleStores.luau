-- Writes that fail on the servers of a story, as the other scenarios inject them: an `UpdateAsync`
-- that errors without writing (a throttle, an outage) or that lands and errors all the same (the
-- answer is Unknown to the server), in the store of the players, of the worlds or of the
-- decisions, for a few calls, drawn from the seed. The store of the worlds is the one the stage's
-- servers keep them in (their own instance with `split`), and a stage made with `span` adds the
-- stores of its chests and loot tables.
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferFormat = require("../transfers/TransferFormat")
local buildName = require("../../src/core/naming/buildName")

local function worldStoreOf(storeName: string): string
    return buildName({ storeName = storeName }, "world", nil, false).store
end

local function troubleStores(stage: TradeTypes.Stage, servers: { string }, rules: number)
    local random = stage.random
    local layout = stage.layout
    local split = (layout.split or layout.span) and not layout.shareName
    local stores = {
        TransferFormat.PLAYER_STORE,
        if split then worldStoreOf(TransferFormat.WORLDS_GAME) else TransferFormat.WORLD_STORE,
        TradeFormat.DECISION_STORE,
    }
    if layout.span then
        for _, extra in TransferFormat.EXTRA_INSTANCES do
            table.insert(stores, worldStoreOf(extra.storeName))
        end
    end
    for _ = 1, rules do
        stage.world.faults.add({
            kind = if random.chance(0.5) then "committedError" else "error",
            op = "UpdateAsync",
            store = stores[random.integer(1, #stores)],
            server = servers[random.integer(1, #servers)],
            chance = random.range(0.2, 0.7),
            count = random.integer(1, 5),
        })
    end
end

return troubleStores
