-- The decision store of the transactions module over one simulated server: its handle on a data
-- store of the fake, with the removal the port of the core does not have, and a read that goes to
-- the service and not to the cache of the server, behind the same latency and injected errors as
-- a `GetAsync`.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local SimFormat = require("../sim/SimFormat")
local TradeFormat = require("./TradeFormat")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")

local function createDecisionStore(server: WorldTypes.Server, world: WorldTypes.World): TransactionTypes.DecisionStore
    local name = TradeFormat.DECISION_STORE
    local store = server.getDataStore(name)
    local scheduler = world.scheduler
    return {
        update = function(id: string, transform: (stored: unknown) -> unknown)
            store:UpdateAsync(id, function(value: unknown): (unknown, { number }?, { [string]: unknown }?)
                return transform(value), nil, nil
            end)
        end,
        remove = function(id: string)
            store:RemoveAsync(id)
        end,
        read = function(id: string): unknown
            local half = world.faults.sampleLatency() / 2
            scheduler.sleep(half, SimFormat.SERVICE_OWNER)
            local fault = world.faults.match("error", "GetAsync", server.name, name, id)
            if fault ~= nil then
                scheduler.sleep(half, server.name)
                error(fault.message or DataStoreFormat.ERROR_SERVICE, 0)
            end
            local value = world.backend.read(name, id)
            scheduler.sleep(half, server.name)
            return value
        end,
    }
end

return createDecisionStore
