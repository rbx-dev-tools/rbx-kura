-- Every scenario, in the order the sweep runs them and the documentation lists them.
local ScenarioTypes = require("./ScenarioTypes")
local awayTimeSkewedClocks = require("./stories/awayTimeSkewedClocks")
local changeOfServer = require("./stories/changeOfServer")
local clockSkew = require("./stories/clockSkew")
local conservationAudit = require("./stories/conservationAudit")
local corruptSlice = require("./stories/corruptSlice")
local dataStoreOutage1Hour = require("./stories/dataStoreOutage1Hour")
local dataStoreOutage5Min = require("./stories/dataStoreOutage5Min")
local erasureWhileConnected = require("./stories/erasureWhileConnected")
local erasureWhileHeld = require("./stories/erasureWhileHeld")
local failedRead = require("./stories/failedRead")
local failedSaveThenTransfer = require("./stories/failedSaveThenTransfer")
local failingMigration = require("./stories/failingMigration")
local floodedInbox = require("./stories/floodedInbox")
local frozenServer = require("./stories/frozenServer")
local frozenServerBuffered = require("./stories/frozenServerBuffered")
local fullServerRenewals = require("./stories/fullServerRenewals")
local fullServerSlotRenewals = require("./stories/fullServerSlotRenewals")
local gameUpdate = require("./stories/gameUpdate")
local giftThenCrash = require("./stories/giftThenCrash")
local isolatedTester = require("./stories/isolatedTester")
local lateRedelivery = require("./stories/lateRedelivery")
local lostReleaseMessage = require("./stories/lostReleaseMessage")
local massDepartures = require("./stories/massDepartures")
local nameVersionChanged = require("./stories/nameVersionChanged")
local ordersWhilePlaying = require("./stories/ordersWhilePlaying")
local ordinaryActionSpam = require("./stories/ordinaryActionSpam")
local orphanTransaction = require("./stories/orphanTransaction")
local passTrials = require("./stories/passTrials")
local placesPublishedApart = require("./stories/placesPublishedApart")
local quickRejoinEveryStep = require("./stories/quickRejoinEveryStep")
local rapidRejoinSameServer = require("./stories/rapidRejoinSameServer")
local receiptGrantImpossible = require("./stories/receiptGrantImpossible")
local receiptReplay = require("./stories/receiptReplay")
local refund = require("./stories/refund")
local refusedString = require("./stories/refusedString")
local rejoinOldPlayerReferenced = require("./stories/rejoinOldPlayerReferenced")
local releaseWrittenButErrored = require("./stories/releaseWrittenButErrored")
local renewalFailing = require("./stories/renewalFailing")
local renewalPeriodMixed = require("./stories/renewalPeriodMixed")
local repairWhileLoading = require("./stories/repairWhileLoading")
local repeatedSaveFailures = require("./stories/repeatedSaveFailures")
local replayedDelivery = require("./stories/replayedDelivery")
local reserveKept100 = require("./stories/reserveKept100")
local reserveKept50 = require("./stories/reserveKept50")
local restartAnnounced = require("./stories/restartAnnounced")
local restartAnnouncedSlowStore = require("./stories/restartAnnouncedSlowStore")
local restoreWhileHeld = require("./stories/restoreWhileHeld")
local rollbackAfterPartialMigration = require("./stories/rollbackAfterPartialMigration")
local sameItemTwoTrades = require("./stories/sameItemTwoTrades")
local scopedIdPlayer = require("./stories/scopedIdPlayer")
local serverCrash = require("./stories/serverCrash")
local serverLosesDataStore = require("./stories/serverLosesDataStore")
local sharedBank = require("./stories/sharedBank")
local sharedCounter = require("./stories/sharedCounter")
local sharedMembers = require("./stories/sharedMembers")
local shutdownDuringPurchase = require("./stories/shutdownDuringPurchase")
local shutdownFiftyPlayers = require("./stories/shutdownFiftyPlayers")
local sliceRenamedDuringRollout = require("./stories/sliceRenamedDuringRollout")
local slotLifecycle = require("./stories/slotLifecycle")
local soup = require("./stories/soup")
local stolenReleasedThenOldWrites = require("./stories/stolenReleasedThenOldWrites")
local switchOffDuringTrade = require("./stories/switchOffDuringTrade")
local switchesUnreadable = require("./stories/switchesUnreadable")
local teleportFreshOnJoin = require("./stories/teleportFreshOnJoin")
local teleportInitFailed = require("./stories/teleportInitFailed")
local teleportSaveFailed = require("./stories/teleportSaveFailed")
local teleportSaveUnknown = require("./stories/teleportSaveUnknown")
local teleportSaved = require("./stories/teleportSaved")
local tradeSpam = require("./stories/tradeSpam")
local transactionInterleaved = require("./stories/transactionInterleaved")
local twoStepRollout = require("./stories/twoStepRollout")
local unboundedList = require("./stories/unboundedList")
local unknownSliceKept = require("./stories/unknownSliceKept")
local unnoticedDeparture = require("./stories/unnoticedDeparture")
local validateBrokenForAll = require("./stories/validateBrokenForAll")
local valueCreatingBug = require("./stories/valueCreatingBug")
local viewWhileHeld = require("./stories/viewWhileHeld")

local scenarios: { ScenarioTypes.Scenario } = {
    changeOfServer,
    rapidRejoinSameServer,
    quickRejoinEveryStep,
    rejoinOldPlayerReferenced,
    releaseWrittenButErrored,
    gameUpdate,
    serverCrash,
    frozenServer,
    frozenServerBuffered,
    unnoticedDeparture,
    lostReleaseMessage,
    clockSkew,
    renewalFailing,
    renewalPeriodMixed,
    stolenReleasedThenOldWrites,
    massDepartures,
    repeatedSaveFailures,
    failedSaveThenTransfer,
    serverLosesDataStore,
    dataStoreOutage5Min,
    dataStoreOutage1Hour,
    failedRead,
    shutdownFiftyPlayers,
    restartAnnounced,
    restartAnnouncedSlowStore,
    fullServerRenewals,
    fullServerSlotRenewals,
    reserveKept50,
    reserveKept100,
    teleportSaved,
    teleportSaveFailed,
    teleportSaveUnknown,
    teleportInitFailed,
    teleportFreshOnJoin,
    viewWhileHeld,
    sharedBank,
    sharedCounter,
    sharedMembers,
    awayTimeSkewedClocks,
    ordinaryActionSpam,
    tradeSpam,
    unboundedList,
    refusedString,
    giftThenCrash,
    replayedDelivery,
    lateRedelivery,
    floodedInbox,
    receiptReplay,
    receiptGrantImpossible,
    shutdownDuringPurchase,
    refund,
    ordersWhilePlaying,
    transactionInterleaved,
    sameItemTwoTrades,
    orphanTransaction,
    switchOffDuringTrade,
    switchesUnreadable,
    conservationAudit,
    valueCreatingBug,
    corruptSlice,
    repairWhileLoading,
    validateBrokenForAll,
    unknownSliceKept,
    failingMigration,
    rollbackAfterPartialMigration,
    sliceRenamedDuringRollout,
    placesPublishedApart,
    twoStepRollout,
    erasureWhileConnected,
    erasureWhileHeld,
    restoreWhileHeld,
    passTrials,
    scopedIdPlayer,
    isolatedTester,
    nameVersionChanged,
    slotLifecycle,
    soup,
}

return scenarios
