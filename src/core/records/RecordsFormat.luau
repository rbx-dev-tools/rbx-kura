-- Constants of the records of a player (N7, N8, design 29.3).

-- The fields a zone of `IN_FLIGHT_ZONES` keeps for good beside the value on its way, by zone: the
-- outcomes the transactions zone resolved (`resolved`, `count`). Any other field of that zone (its
-- `pending` transaction, or one a newer build adds) is on its way.
local KEPT_FIELDS: { [string]: { [string]: boolean } } = { tx = { resolved = true, count = true } }

return table.freeze({
    -- The owner zones of the core: the index in a profile, the members in a world record.
    INDEX_ZONE = "index",
    MEMBERS_ZONE = "members",
    -- The name of the plug-in of the core that owns them (design 11.1).
    PLUGIN_NAME = "records",
    -- The bounds of a kind a game declares without one (design 29.3).
    DEFAULT_MAX_SLOTS = 5,
    DEFAULT_MAX_MEMBER_RECORDS = 50,
    -- A creation that has not started the load of its record this long after its first save
    -- gives up: a creating entry of a world is then known to be stale once its key is still
    -- absent `MEMBER_STALE_SECONDS` after it was written (the load itself ends within
    -- the load timeout, 90 to 150 s with the renewal period, and the clocks of two servers may disagree by minutes).
    CREATE_DEADLINE_SECONDS = 60,
    MEMBER_STALE_SECONDS = 600,
    -- How long the completion of an index waits between two tries of a deletion that found its
    -- record held elsewhere, and how many tries it makes before it leaves the entry to the next
    -- load of the profile.
    COMPLETE_RETRY_SECONDS = 15,
    COMPLETE_TRIES = 4,
    -- The zones of the modules that hold value on its way (design 11.3, 11.4): the outbox, the
    -- deposits not applied yet, the parked ones, and a transaction. A record with an entry in any
    -- of them refuses its deletion ("Busy"): removing it would lose that value.
    IN_FLIGHT_ZONES = table.freeze({ "outbox", "inbox", "parked", "tx" }),
    KEPT_FIELDS = table.freeze(KEPT_FIELDS),
})
