-- Every conformance case, in the order a runner goes through them. A runner on a Roblox server
-- (a jest suite, say) loops over this list with its own harness and skips the cases whose `needs`
-- it cannot provide.
local ConformanceTypes = require("./ConformanceTypes")
local committedWriteThenError = require("./cases/committedWriteThenError")
local errorBeforeWrite = require("./cases/errorBeforeWrite")
local experienceBudgetThrottles = require("./cases/experienceBudgetThrottles")
local hourlyVersions = require("./cases/hourlyVersions")
local lateCommitLandsLater = require("./cases/lateCommitLandsLater")
local luauTableSemantics = require("./cases/luauTableSemantics")
local metadataSizePerKey = require("./cases/metadataSizePerKey")
local refusesInvalidUtf8 = require("./cases/refusesInvalidUtf8")
local refusesUnstorableValues = require("./cases/refusesUnstorableValues")
local removeReturnsOldValue = require("./cases/removeReturnsOldValue")
local serverQueueOverflows = require("./cases/serverQueueOverflows")
local setThenGet = require("./cases/setThenGet")
local storePerPlayer = require("./cases/storePerPlayer")
local storesBuffers = require("./cases/storesBuffers")
local transformErrorDoesNotWrite = require("./cases/transformErrorDoesNotWrite")
local uncachedReadSeesService = require("./cases/uncachedReadSeesService")
local updateClearsUserIdsAndMetadata = require("./cases/updateClearsUserIdsAndMetadata")
local updateNilCancels = require("./cases/updateNilCancels")
local updateRerunsOnConflict = require("./cases/updateRerunsOnConflict")
local updateTransformsValue = require("./cases/updateTransformsValue")
local updatedTimeIsServiceClock = require("./cases/updatedTimeIsServiceClock")
local userIdsPerKey = require("./cases/userIdsPerKey")

local conformanceCases: { ConformanceTypes.Case } = {
    setThenGet,
    uncachedReadSeesService,
    updateTransformsValue,
    updateNilCancels,
    updateRerunsOnConflict,
    removeReturnsOldValue,
    updateClearsUserIdsAndMetadata,
    userIdsPerKey,
    metadataSizePerKey,
    transformErrorDoesNotWrite,
    refusesUnstorableValues,
    refusesInvalidUtf8,
    storesBuffers,
    updatedTimeIsServiceClock,
    hourlyVersions,
    committedWriteThenError,
    errorBeforeWrite,
    lateCommitLandsLater,
    experienceBudgetThrottles,
    serverQueueOverflows,
    luauTableSemantics,
    storePerPlayer,
}

return conformanceCases
