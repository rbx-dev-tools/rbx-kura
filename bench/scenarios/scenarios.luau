-- Every scenario, in the order the sweep runs them and the documentation lists them.
local ScenarioTypes = require("./ScenarioTypes")
local changeOfServer = require("./stories/changeOfServer")
local clockSkew = require("./stories/clockSkew")
local dataStoreOutage1Hour = require("./stories/dataStoreOutage1Hour")
local dataStoreOutage5Min = require("./stories/dataStoreOutage5Min")
local frozenServer = require("./stories/frozenServer")
local frozenServerBuffered = require("./stories/frozenServerBuffered")
local giftThenCrash = require("./stories/giftThenCrash")
local lostReleaseMessage = require("./stories/lostReleaseMessage")
local massDepartures = require("./stories/massDepartures")
local rapidRejoinSameServer = require("./stories/rapidRejoinSameServer")
local receiptGrantImpossible = require("./stories/receiptGrantImpossible")
local receiptReplay = require("./stories/receiptReplay")
local rejoinOldPlayerReferenced = require("./stories/rejoinOldPlayerReferenced")
local releaseWrittenButErrored = require("./stories/releaseWrittenButErrored")
local repeatedSaveFailures = require("./stories/repeatedSaveFailures")
local serverCrash = require("./stories/serverCrash")
local serverLosesDataStore = require("./stories/serverLosesDataStore")
local shutdownDuringPurchase = require("./stories/shutdownDuringPurchase")
local shutdownFiftyPlayers = require("./stories/shutdownFiftyPlayers")
local soup = require("./stories/soup")
local stolenReleasedThenOldWrites = require("./stories/stolenReleasedThenOldWrites")
local transactionInterleaved = require("./stories/transactionInterleaved")
local unnoticedDeparture = require("./stories/unnoticedDeparture")

local scenarios: { ScenarioTypes.Scenario } = {
    changeOfServer,
    rapidRejoinSameServer,
    rejoinOldPlayerReferenced,
    releaseWrittenButErrored,
    serverCrash,
    frozenServer,
    frozenServerBuffered,
    unnoticedDeparture,
    lostReleaseMessage,
    clockSkew,
    stolenReleasedThenOldWrites,
    massDepartures,
    repeatedSaveFailures,
    serverLosesDataStore,
    dataStoreOutage5Min,
    dataStoreOutage1Hour,
    shutdownFiftyPlayers,
    giftThenCrash,
    receiptReplay,
    receiptGrantImpossible,
    shutdownDuringPurchase,
    transactionInterleaved,
    soup,
}

return scenarios
