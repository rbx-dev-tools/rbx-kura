-- Every transaction scenario, in the order the sweep runs them and the documentation lists them.
local TradeTypes = require("./TradeTypes")
local absentParticipant = require("./stories/absentParticipant")
local createBudgetStory = require("./stories/createBudgetStory")
local createChestStory = require("./stories/createChestStory")
local createCreationStory = require("./stories/createCreationStory")
local createFrenzyStory = require("./stories/createFrenzyStory")
local createGroundStory = require("./stories/createGroundStory")
local createSaveFailStory = require("./stories/createSaveFailStory")
local creditDuringPending = require("./stories/creditDuringPending")
local deathDrop = require("./stories/deathDrop")
local decisionStoreDown = require("./stories/decisionStoreDown")
local frozenCoordinator = require("./stories/frozenCoordinator")
local latePrepare = require("./stories/latePrepare")
local orphanSweep = require("./stories/orphanSweep")
local prepareFails = require("./stories/prepareFails")
local sameItemTwoTrades = require("./stories/sameItemTwoTrades")
local storeSpan = require("./stories/storeSpan")
local tradeSoup = require("./stories/tradeSoup")
local tradeSoupSwarm = require("./stories/tradeSoupSwarm")
local transactionInterleaved = require("./stories/transactionInterleaved")
local worldPurchase = require("./stories/worldPurchase")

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
    tradeSoupSwarm,
    createCreationStory(false),
    createCreationStory(true),
    createChestStory(false),
    createChestStory(true),
    createGroundStory(false),
    createGroundStory(true),
    createFrenzyStory(false),
    createFrenzyStory(true),
    deathDrop,
    storeSpan,
    createSaveFailStory(),
    createBudgetStory(20, 0),
    createBudgetStory(20, 1),
    createBudgetStory(20, 10),
    createBudgetStory(100, 0),
    createBudgetStory(100, 1),
    createBudgetStory(100, 10),
    createBudgetStory(300, 0),
    createBudgetStory(300, 1),
    createBudgetStory(300, 10),
    worldPurchase,
}

return tradeScenarios
