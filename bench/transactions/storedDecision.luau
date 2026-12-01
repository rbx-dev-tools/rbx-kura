-- The decision a decision key holds, read from the service itself, for specs. Nil when absent.
local TradeFormat = require("./TradeFormat")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")
local readDecision = require("../../src/modules/transactions/readDecision")

local function storedDecision(world: WorldTypes.World, id: string): TransactionTypes.Decision?
    return readDecision((world.backend.read(TradeFormat.DECISION_STORE, id)))
end

return storedDecision
