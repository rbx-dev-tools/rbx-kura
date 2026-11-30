-- Constants of the dropped items (requirement T1, design 11.3).
return table.freeze({
    -- The zone of `meta` that lists what a record has on the ground. Owner zone.
    ZONE_GROUND = "ground",
    -- An item nobody picked up goes back to its owner after this long. It goes back earlier when
    -- the owner takes it, and at the owner's next load when the session ended meanwhile.
    DROP_RETURN_SECONDS = 300,
})
