-- Constants of the sweep: its tiers, its workers and what each may take of the host.
return table.freeze({
    -- Seeds of each scenario when `--seeds` is not given: the full sweep, run before a merge.
    FULL_SEEDS = 40,
    -- The quick tier (`--quick`), for development and CI: these seeds of the scenarios below, in a
    -- few seconds with workers and under a minute in one process.
    QUICK_SEEDS = 5,
    -- One or two scenarios per guarantee of the core, the cheap ones where there is a choice, and
    -- the soup. What only the full sweep runs: the long outages and departures
    -- (dataStoreOutage1Hour, massDepartures, serverLosesDataStore), the large values
    -- (unboundedList), the variants of a quick scenario, and most scenarios of the modules a
    -- library may not have.
    QUICK_SCENARIOS = table.freeze({
        "changeOfServer",
        "releaseWrittenButErrored",
        "serverCrash",
        "frozenServer",
        "lostReleaseMessage",
        "clockSkew",
        "renewalFailing",
        "stolenReleasedThenOldWrites",
        "repeatedSaveFailures",
        "failedSaveThenTransfer",
        "dataStoreOutage5Min",
        "failedRead",
        "shutdownFiftyPlayers",
        "ordinaryActionSpam",
        "tradeSpam",
        "refusedString",
        "giftThenCrash",
        "receiptReplay",
        "transactionInterleaved",
        "replayedDelivery",
        "corruptSlice",
        "failingMigration",
        "soup",
    }),
    -- Workers started when `--jobs` is not given: one per core, at most this many.
    MAX_JOBS = 8,
    -- What one run may take in a worker, by default: real seconds and megabytes of Luau heap.
    -- `--run-seconds` and `--run-mb` change them. The slowest run takes a few seconds and a few
    -- hundred megabytes; a run that never comes to rest grows by gigabytes a minute.
    RUN_SECONDS = 300,
    RUN_MB = 1024,
    -- The sweep kills a worker whose run passed its time by this much more: the run's own guard
    -- did not stop it (a thread that never yields is out of its reach).
    KILL_GRACE_SECONDS = 30,
    -- The lines a worker answers with, on its standard output. Any other line is ignored.
    OUTCOME_PREFIX = "@outcome ",
    FAILED_PREFIX = "@failed ",
})
