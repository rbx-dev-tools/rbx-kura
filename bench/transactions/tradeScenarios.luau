-- Every transaction scenario, in the order the sweep runs them and the documentation lists them.
local TradeTypes = require("./TradeTypes")
local absentParticipant = require("./stories/absentParticipant")
local createChestStory = require("./stories/createChestStory")
local createCreationStory = require("./stories/createCreationStory")
local createFrenzyStory = require("./stories/createFrenzyStory")
local createGroundStory = require("./stories/createGroundStory")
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
    worldPurchase,
}

return tradeScenarios
