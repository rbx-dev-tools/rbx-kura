-- Every conformance case, in the order a runner goes through them. A runner on a Roblox server
-- (a jest suite, say) loops over this list with its own harness and skips the cases whose `needs`
-- it cannot provide.
local ConformanceTypes = require("./ConformanceTypes")
local committedWriteThenError = require("./cases/committedWriteThenError")
local errorBeforeWrite = require("./cases/errorBeforeWrite")
local experienceBudgetThrottles = require("./cases/experienceBudgetThrottles")
local hourlyVersions = require("./cases/hourlyVersions")
local keyThroughputLimit = require("./cases/keyThroughputLimit")
local refusesUnstorableValues = require("./cases/refusesUnstorableValues")
local removeReturnsOldValue = require("./cases/removeReturnsOldValue")
local serverQueueOverflows = require("./cases/serverQueueOverflows")
local setThenGet = require("./cases/setThenGet")
local transformErrorDoesNotWrite = require("./cases/transformErrorDoesNotWrite")
local updateNilCancels = require("./cases/updateNilCancels")
local updateRerunsOnConflict = require("./cases/updateRerunsOnConflict")
local updateTransformsValue = require("./cases/updateTransformsValue")
local updatedTimeIsServiceClock = require("./cases/updatedTimeIsServiceClock")

local conformanceCases: { ConformanceTypes.Case } = {
    setThenGet,
    updateTransformsValue,
    updateNilCancels,
    updateRerunsOnConflict,
    removeReturnsOldValue,
    transformErrorDoesNotWrite,
    refusesUnstorableValues,
    updatedTimeIsServiceClock,
    hourlyVersions,
    committedWriteThenError,
    errorBeforeWrite,
    experienceBudgetThrottles,
    serverQueueOverflows,
    keyThroughputLimit,
}

return conformanceCases
