-- Every transaction scenario, in the order the sweep runs them and the documentation lists them.
local TradeTypes = require("./TradeTypes")
local absentParticipant = require("./stories/absentParticipant")
local creditDuringPending = require("./stories/creditDuringPending")
local decisionStoreDown = require("./stories/decisionStoreDown")
local frozenCoordinator = require("./stories/frozenCoordinator")
local latePrepare = require("./stories/latePrepare")
local orphanSweep = require("./stories/orphanSweep")
local prepareFails = require("./stories/prepareFails")
local sameItemTwoTrades = require("./stories/sameItemTwoTrades")
local tradeSoup = require("./stories/tradeSoup")
local transactionInterleaved = require("./stories/transactionInterleaved")

local tradeScenarios: { TradeTypes.Scenario } = {
    transactionInterleaved,
    sameItemTwoTrades,
    frozenCoordinator,
    latePrepare,
    absentParticipant,
    orphanSweep,
    prepareFails,
    creditDuringPending,
    decisionStoreDown,
    tradeSoup,
}

return tradeScenarios
