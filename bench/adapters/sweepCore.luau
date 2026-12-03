-- The tool `sweep` of the core's adapter (capability `sweep`, requirement T6): the decision keys
-- `ids` cleared by `sweepTransactionsAsync` of the transactions module, through short sessions on the
-- tool's machine, the way the trade scenarios sweep (`sweepPortsOf`). `store` is a core
-- started there with the slice and the operations of the test game: the load of a short session
-- resolves the transaction a record is prepared for, by the module registered here on its host,
-- and may have to apply its steps. Yields. True when no key was left for a later sweep.
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TradeTypes = require("../transactions/TradeTypes")
local WorldTypes = require("../sim/WorldTypes")
local hostOf = require("../../src/core/store/hostOf")
local registerTransactions = require("../../modules/transactions/registerTransactions")
local sweepPortsOf = require("../transactions/sweepPortsOf")
local sweepTransactionsAsync = require("../../modules/transactions/sweepTransactions")

local function sweepCore(
    server: WorldTypes.Server,
    store: KuraTypes.Store,
    services: ServiceTypes.Services,
    ids: { string }
): boolean
    -- Created for its plug-in on the host and its built-in decision store; the tool starts no
    -- transaction.
    local _, state = registerTransactions(hostOf(store))
    local decisions = state.decisions
    local core: TradeTypes.SweepCore = {
        host = hostOf(store),
        services = services,
        loadQuiet = function(id: KuraTypes.Id): (KuraTypes.Session?, string?)
            local result = store.loadAsync(id, nil, "quiet")
            if result.ok then
                return result.value, nil
            end
            return nil, result.reason
        end,
        release = function(session: KuraTypes.Session): KuraTypes.SaveOutcome
            return store.releaseAsync(session)
        end,
    }
    local report = sweepTransactionsAsync(sweepPortsOf(core, decisions, server.sleep), ids)
    return #report.left == 0
end

return sweepCore
