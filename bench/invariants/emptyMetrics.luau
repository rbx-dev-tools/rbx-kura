-- The measures of a run before any check has added to them. Annotated with the type, so the type
-- checker holds it to every field of `InvariantTypes.Metrics`: a reader that fills the measures in
-- by name (`decodeOutcome`) starts from it and needs no cast.
local InvariantTypes = require("./InvariantTypes")

local function emptyMetrics(): InvariantTypes.Metrics
    local metrics: InvariantTypes.Metrics = {
        staleWindows = {},
        maxStaleSeconds = 0,
        dataLostSeconds = 0,
        dataLostActions = 0,
        itemsLost = 0,
        coinsDuplicated = 0,
        coinsDestroyed = 0,
        coinsInTransit = 0,
        preparedAtRest = 0,
        loads = 0,
        loadFailures = 0,
        maxLoadSeconds = 0,
        kicks = 0,
        maxShutdownSeconds = 0,
        shutdownsKilled = 0,
        erroredWrites = 0,
        erroredWritesRecognised = 0,
        recognisesOwnWrite = false,
        releasesMisreported = 0,
        releases = 0,
        threadErrors = 0,
        writeShare = 0,
        serverWriteShare = 0,
        throttled = 0,
    }
    return metrics
end

return emptyMetrics
