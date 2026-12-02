-- Constants of the invariant checker.
local InvariantTypes = require("./InvariantTypes")
local SessionFormat = require("../../src/core/session/SessionFormat")
local ViewFormat = require("../../src/core/view/ViewFormat")

-- The game events through which value leaves a profile.
local OUTFLOWS: { [string]: boolean } = {
    gift = true,
    trade = true,
    drop = true,
    depositItem = true,
    depositCoins = true,
    -- Coins put into the shared bank of a guild (design 34).
    bankDeposit = true,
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
    { name = "preparedAtRest", fold = "sum", into = "preparedAtRest" },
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
    { name = "writeShare", fold = "max", into = "maxWriteShare" },
    { name = "serverWriteShare", fold = "max", into = "maxServerWriteShare" },
    { name = "throttled", fold = "sum", into = "throttled" },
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
    -- The span the library's writes are counted over against its allowance (E3), and what a
    -- minute of commits may hold more than a minute of sends: the writes of two more seconds.
    RESERVE_WINDOW_SECONDS = 60,
    RESERVE_WINDOW_SLACK = 2 / 60,
    -- How long after a switch was turned off its channel may still let value through (X1). The
    -- design polls the switches every 30 seconds; the bench allows twice that.
    SWITCH_BOUND_SECONDS = 60,
    -- How long a bug that creates value may go unseen by the audit (I3): a day.
    AUDIT_DELAY_SECONDS = 86400,
    -- How long the server a player was teleported to may take to load their record (E9): the
    -- source released it before it sent the player, so the load finds it free. A load that waits
    -- for a release or a takeover takes longer than this.
    TELEPORT_LOAD_SECONDS = 5,
    -- How long a teleported player may be without a session on a server that lives on, before
    -- the checker says they never got one.
    TELEPORT_SESSION_SECONDS = 60,
    -- The most the renewals of a full server may take of the write budget of the experience
    -- (E10): the share the library states, `SessionFormat.RENEW_BUDGET_SHARE`.
    RENEW_BUDGET_SHARE = SessionFormat.RENEW_BUDGET_SHARE,
    -- How long before the time of an announced restart a server saves its records again (E8): the
    -- lead the library states.
    RESTART_SAVE_LEAD_SECONDS = SessionFormat.RESTART_SAVE_LEAD_SECONDS,
    -- How long after the announcement, or after the second moment as the restart nears, the call
    -- of the save may be made: at once, or once a save already in flight is back, at the slowest
    -- latency of the restart scenarios (three seconds), with half a second of margin. A save
    -- called later is not that save. A renewal period is 8 to 10 s (`RENEW_PERIOD_SECONDS` with
    -- `RENEW_JITTER`), so a periodic save is called in this span about 3.5 times in 9 for one
    -- record, and a library that ignores the announcement fails on any run that holds a few.
    RESTART_CALL_SECONDS = 3.5,
    -- How long that save may take to land: the call, then the slowest latency, with margin.
    RESTART_SAVE_SECONDS = 8,
    -- How old a state of the key a view may show (A17): what a holder saved trails its memory by a
    -- renewal period, a read may come from the cache, and a view is kept `ViewFormat.SECONDS`.
    VIEW_STALE_SECONDS = SessionFormat.RENEW_PERIOD_SECONDS + SessionFormat.CACHE_WINDOW_SECONDS + ViewFormat.SECONDS,
    -- How far over the true gap a time away may be (A20): the last renewal that landed before a
    -- crash is the last owner write, one renewal period at most before it (design 29.5).
    AWAY_OVER_SECONDS = SessionFormat.RENEW_PERIOD_SECONDS,
    -- Two stamps of the service are kept to the millisecond: what the time away may differ by.
    AWAY_STAMP_SECONDS = 0.002,
})
