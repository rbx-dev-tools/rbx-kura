-- The decision store a game gets when it passes none (design 11.4, "The built-in decision
-- store"): one data store of the instance, named by the naming function (`host.storeName`, N3),
-- reached through the data store port of the instance, so it follows the storage the instance
-- chose (Roblox's data stores, or the memory stores of a Studio with no access, A18).
--
-- A data store and not a MemoryStore: a commit decision must outlive every participant that holds
-- the future state, for as long as that player stays away, and a MemoryStore item expires after
-- 45 days at most and is not durable (requirements section 0). The calls are those the protocol
-- was proved with: `UpdateAsync` as the compare and set, `RemoveAsync`, and a read that is never
-- served from the cache of the server (`getFresh`, design 6.5).
--
-- Every call yields and may raise, as the service does; `callDecisions` tries again.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")

local function createDecisionStore(host: PlayerDataTypes.Host): (TransactionTypes.DecisionStore, string)
    local name = host.storeName(TransactionFormat.DECISION_KIND)
    local dataStores = host.services.dataStores
    local count = host.services.report.count
    local store: ServiceTypes.DataStore? = nil
    local warned = false
    local function opened(): ServiceTypes.DataStore
        -- Opened at the first call, not at the start: a game that never trades opens nothing.
        local current = store
        if current ~= nil then
            return current
        end
        local made = dataStores.get(name)
        store = made
        return made
    end
    local decisions: TransactionTypes.DecisionStore = {
        update = function(id: string, transform: (stored: unknown) -> unknown)
            count("transactions.decisionWrites", 1)
            opened():UpdateAsync(id, function(value: unknown): (unknown, { number }?, { [string]: unknown }?)
                -- A decision holds no game data and no user id (N6): it keeps none.
                return transform(value), nil, nil
            end)
        end,
        remove = function(id: string)
            local current = opened()
            local remove = current.RemoveAsync
            if remove == nil then
                -- Services a game made itself, with no removal: every decision key would stay.
                if not warned then
                    warned = true
                    host.services.report.warn(
                        `transactions: the data store port has no RemoveAsync, the decision keys stay in {name}`
                    )
                end
                error("transactions: the data store port has no RemoveAsync", 0)
            end
            count("transactions.decisionRemovals", 1)
            remove(current, id)
        end,
        read = function(id: string): unknown
            count("transactions.decisionReads", 1)
            return (dataStores.getFresh(name, id))
        end,
    }
    return decisions, name
end

return createDecisionStore
