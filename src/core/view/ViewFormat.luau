-- The figures of the views (requirement A17, design 29.1). How long a view is kept and how many are kept
-- are constants, as `HealthFormat`'s are: no game tunes them. `READS_PER_MINUTE` is the default of
-- the option `viewReadsPerMinute` (ControlFormat); the floor is not a trade-off of the game: it is
-- what keeps a view from delaying a load.

return table.freeze({
    -- A visit or a profile card reads the same record several times in a row: three renewal
    -- periods of staleness at most.
    SECONDS = 30,
    -- A few views per player of a full server.
    ENTRIES = 200,
    -- Half of the 120 requests a server with no player starts with (requirements section 0).
    READS_PER_MINUTE = 60,
    -- The `GetAsync` requests a view leaves to the server: about the fresh reads of two loads
    -- waiting for a takeover (design 7.5). Under it a view is refused with `Limited` before it
    -- sends anything, so views give way to loads and never the reverse.
    BUDGET_FLOOR = 30,
    -- The reads of the views are counted over this long.
    WINDOW_SECONDS = 60,
})
