-- Constants of the invariant checker.
local InvariantTypes = require("./InvariantTypes")

-- The game events through which value leaves a profile.
local OUTFLOWS: { [string]: boolean } = {
    gift = true,
    trade = true,
    drop = true,
    depositItem = true,
    depositCoins = true,
}
-- The requirement a refused load answers to, by the reason the load was refused with.
local REFUSALS: { [string]: string } = {
    MigrationFailed = "S2",
    NewerData = "S3",
    Corrupt = "I4",
}
-- Every measure of `InvariantTypes.Metrics`, once, in the order the digest of a run writes them
-- (`fingerprintRun`), with how a sweep folds it. The one list of the measures: the digest, the
-- line a worker answers with (`encodeOutcome`, `decodeOutcome`) and the summary of a sweep
-- (`summariseSeeds`) all go through it, and `InvariantFormat.spec.luau` holds it equal to the
-- measures of a real report, so a measure added to the checks cannot be left out of any of them.
local METRICS: { InvariantTypes.MetricFold } = {
    { name = "staleWindows", fold = "list" },
    { name = "maxStaleSeconds", fold = "max", into = "maxStaleSeconds" },
    { name = "dataLostSeconds", fold = "max", into = "maxDataLostSeconds" },
    { name = "dataLostActions", fold = "max", into = "maxDataLostActions" },
    { name = "itemsLost", fold = "sum", into = "itemsLost" },
    { name = "coinsDuplicated", fold = "sum", into = "coinsDuplicated" },
    { name = "coinsDestroyed", fold = "sum", into = "coinsDestroyed" },
    { name = "coinsInTransit", fold = "sum", into = "coinsInTransit" },
    { name = "loads", fold = "sum", into = "loads" },
    { name = "loadFailures", fold = "sum", into = "loadFailures" },
    { name = "maxLoadSeconds", fold = "max", into = "maxLoadSeconds" },
    { name = "kicks", fold = "sum", into = "kicks" },
    { name = "maxShutdownSeconds", fold = "max", into = "maxShutdownSeconds" },
    { name = "shutdownsKilled", fold = "sum", into = "shutdownsKilled" },
    { name = "erroredWrites", fold = "sum", into = "erroredWrites" },
    { name = "erroredWritesRecognised", fold = "sum", into = "erroredWritesRecognised" },
    { name = "releasesMisreported", fold = "sum", into = "releasesMisreported" },
    { name = "releases", fold = "sum", into = "releases" },
    { name = "threadErrors", fold = "sum", into = "threadErrors" },
    { name = "recognisesOwnWrite", fold = "any", into = "recognisesOwnWrite" },
}
-- The operations of the test game that bring coins into a record, for the audit.
local SOURCES: { [string]: boolean } = {
    earn = true,
    grantPurchase = true,
    giftCredit = true,
}

return table.freeze({
    OUTFLOWS = OUTFLOWS,
    REFUSALS = REFUSALS,
    SOURCES = SOURCES,
    METRICS = table.freeze(METRICS),
    -- How long after a switch was turned off its channel may still let value through (X1). The
    -- design polls the switches every 30 seconds; the bench allows twice that.
    SWITCH_BOUND_SECONDS = 60,
    -- How long a bug that creates value may go unseen by the audit (I3): a day.
    AUDIT_DELAY_SECONDS = 86400,
})
