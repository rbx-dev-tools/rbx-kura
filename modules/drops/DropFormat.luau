-- Constants of the dropped items (requirement T1, design 11.3).
return table.freeze({
    -- The zone of `meta` that lists what a record has on the ground. Owner zone.
    ZONE_GROUND = "ground",
    -- An item nobody picked up goes back to its owner after this long. It goes back earlier when
    -- the owner takes it, and at the owner's next load when the session ended meanwhile. A
    -- constant, not an option (decided by the owner on 2026-12-03): the return is what keeps an
    -- item nobody takes from being lost, so no game setting changes it.
    DROP_RETURN_SECONDS = 300,
    -- The most items one record has on the ground at once (tunable C1). One more is refused with
    -- "TooMany" before anything is marked: the zone stays bounded and the item stays the owner's.
    GROUND_MAX_ITEMS = 50,
})
