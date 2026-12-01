-- The ports of `sweepTransactions` on one server: short sessions through the quiet load of the core
-- (`openSweepSession`), the decision store the transactions module of that server writes, and the
-- clock of the server. The one copy the trade scenarios (`createTradeNode`) and the sweep tool of
-- the core's adapter (`createCoreSweep`) both build their sweep on.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TradeTypes = require("./TradeTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local openSweepSession = require("./openSweepSession")

local function sweepPortsOf(
    core: TradeTypes.SweepCore,
    decisions: TransactionTypes.DecisionStore,
    wait: (seconds: number) -> number
): TransactionTypes.SweepPorts
    return {
        decisions = decisions,
        open = function(record: string): (PlayerDataTypes.Session?, string?)
            return openSweepSession(core, record)
        end,
        close = function(session: PlayerDataTypes.Session)
            core.release(session)
        end,
        zone = core.host.zone,
        wait = wait,
    }
end

return sweepPortsOf
