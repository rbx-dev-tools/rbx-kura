local DataStoreTypes = require("../../fakes/DataStoreTypes")
local SimTypes = require("../../sim/SimTypes")
local TradeTypes = require("../TradeTypes")
local runTradeSoup = require("../runTradeSoup")

local scenario: TradeTypes.Scenario = {
    name = "tradeSoup",
    summary = "Fifteen minutes of everything on three servers and eight players: trades, gifts, "
        .. "coins earned, players who change server, writes that fail or land and raise in "
        .. "either store, a server that freezes and wakes up, a server that crashes.",
    proves = { "T2", "T1", "I1", "E2", "P1", "T6" },
    patterns = {},
    run = function(stage)
        runTradeSoup(stage, {
            freezes = 2,
            crashes = 1,
            pickFault = function(random: SimTypes.Prng): DataStoreTypes.FaultRule?
                local rule: DataStoreTypes.FaultRule = {
                    kind = if random.chance(0.5) then "committedError" else "error",
                }
                return rule
            end,
        })
    end,
}

return scenario
