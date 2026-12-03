-- Writes that fail on the servers of a story, as the other scenarios inject them: an `UpdateAsync`
-- that errors without writing (a throttle, an outage) or that lands and errors all the same (the
-- answer is Unknown to the server), in the store of the players, of the worlds or of the
-- decisions, for a few calls, drawn from the seed.
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferFormat = require("../transfers/TransferFormat")

local STORES = { TransferFormat.PLAYER_STORE, TransferFormat.WORLD_STORE, TradeFormat.DECISION_STORE }

local function troubleStores(stage: TradeTypes.Stage, servers: { string }, rules: number)
    local random = stage.random
    for _ = 1, rules do
        stage.world.faults.add({
            kind = if random.chance(0.5) then "committedError" else "error",
            op = "UpdateAsync",
            store = STORES[random.integer(1, #STORES)],
            server = servers[random.integer(1, #servers)],
            chance = random.range(0.2, 0.7),
            count = random.integer(1, 5),
        })
    end
end

return troubleStores
