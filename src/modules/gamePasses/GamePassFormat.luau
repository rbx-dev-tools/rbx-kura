-- Constants of the game-pass module (requirement T7).
return table.freeze({
    PLUGIN_NAME = "gamePasses",
    -- The field of `meta` the module owns: pass id (as text) -> true, for the passes whose
    -- permanent good this record was granted.
    ZONE = "passes",
    -- Between two tries of the check of one pass when it raised, in seconds; after the last try
    -- the status is `Unknown`, never `None`.
    CHECK_RETRY_SECONDS = table.freeze({ 1, 2, 4 }),
    CHECK_RETRY_LAST_SECONDS = 4,
    CHECK_RETRY_JITTER = 0.25,
    -- Between two tries of the grant of a pass the core refused (a trade reserves the slice, the
    -- game's `argsOf` raised), in seconds. After the last try the good waits for the next
    -- load or `refresh`.
    GRANT_RETRY_SECONDS = table.freeze({ 2, 5, 15, 30, 60 }),
    GRANT_RETRY_JITTER = 0.25,
    -- Counters (X3).
    COUNT_GRANTED = "gamePasses.granted",
    COUNT_GRANT_REFUSED = "gamePasses.refused.grant",
    COUNT_CHECK_FAILED = "gamePasses.check.failed",
    COUNT_UNKNOWN = "gamePasses.check.unknown",
})
