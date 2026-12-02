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
        -- E8 with the slow store (the cheaper of the two restart scenarios), the reserve of the
        -- budget (E3), and a rejoin at every step of a release.
        "restartAnnouncedSlowStore",
        "reserveKept50",
        "quickRejoinEveryStep",
        "viewWhileHeld",
        "sharedBank",
        "soup",
    }),
    -- Workers started when `--jobs` is not given: one per core, at most this many.
    MAX_JOBS = 8,
    -- The sweep kills a worker whose run passed its time by this much more: the run's own guard
    -- did not stop it (a thread that never yields is out of its reach).
    KILL_GRACE_SECONDS = 30,
    -- How often the sweep looks for a run that passed `killAfter`, in real seconds.
    MONITOR_SECONDS = 0.25,
    -- How long the sweep waits for a worker it is done with to exit and to close its error
    -- output, in real seconds: a launcher in front of Lune may keep the output open after its end.
    BURY_SECONDS = 5,
    -- The lines a worker answers with, on its standard output. Any other line is ignored.
    OUTCOME_PREFIX = "@outcome ",
    FAILED_PREFIX = "@failed ",
})
