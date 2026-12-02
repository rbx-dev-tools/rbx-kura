-- The tool `sweep` of the core's adapter (capability `sweep`, requirement T6): the decision keys
-- `ids` cleared by `sweepTransactions` of the transactions module, through short sessions on the
-- tool's machine, the way the trade scenarios sweep (`sweepPortsOf`). `playerData` is a core
-- started there with the slice and the operations of the test game: the load of a short session
-- resolves the transaction a record is prepared for, by the module registered here on its host,
-- and may have to apply its steps. Yields. True when no key was left for a later sweep.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TradeTypes = require("../transactions/TradeTypes")
local WorldTypes = require("../sim/WorldTypes")
local registerTransactions = require("../../src/modules/transactions/registerTransactions")
local sweepPortsOf = require("../transactions/sweepPortsOf")
local sweepTransactions = require("../../src/modules/transactions/sweepTransactions")

local function sweepCore(
    server: WorldTypes.Server,
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    ids: { string }
): boolean
    -- Created for its plug-in on the host and its built-in decision store; the tool starts no
    -- transaction.
    local _, state = registerTransactions(playerData.host)
    local decisions = state.decisions
    local core: TradeTypes.SweepCore = {
        host = playerData.host,
        services = services,
        loadQuiet = function(id: PlayerDataTypes.Id): (PlayerDataTypes.Session?, string?)
            local result = playerData.loadAsync(id, nil, "quiet")
            if result.ok then
                return result.value, nil
            end
            return nil, result.reason
        end,
        release = function(session: PlayerDataTypes.Session): PlayerDataTypes.SaveOutcome
            return playerData.releaseAsync(session)
        end,
    }
    local report = sweepTransactions(sweepPortsOf(core, decisions, server.sleep), ids)
    return #report.left == 0
end

return sweepCore
