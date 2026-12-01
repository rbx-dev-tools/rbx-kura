-- The decision store of the transactions module for the core's adapter (`DecisionStore`): one data
-- store of the simulated server, with the removal the port of the core does not have yet, and a
-- read that goes to the service and not to the cache of the server (`getFresh`).
--
-- The transaction scenarios have their own (`bench/transactions/createDecisionStore`), built on
-- the world; an adapter is given its server only, whose fresh read draws the same latency and the
-- same injected faults.
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")

local function createCoreDecisions(server: WorldTypes.Server, name: string): TransactionTypes.DecisionStore
    local store = server.getDataStore(name)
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
            return (server.getFresh(name, id))
        end,
    }
end

return createCoreDecisions
