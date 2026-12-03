-- Constants of the naming function (design 11.7).

return table.freeze({
    SEPARATOR = ".",
    -- A data store name and a key name hold 50 characters at most.
    MAX_STORE_LENGTH = 50,
    MAX_KEY_LENGTH = 50,
    PLAYER_PREFIX = "u",
    WORLD_PREFIX = "w",
    -- What a part of a name may hold: letters, digits, underscores and dashes, never a separator.
    PART_PATTERN = "^[%w_%-]+$",
    -- The store kinds of the core. The main kind, players, is stored under the store name itself;
    -- every other kind under `<storeName>.<kind>`.
    PLAYER_KIND = "player",
    WORLD_KIND = "world",
    QUARANTINE_KIND = "quarantine",
    -- The kinds whose store a game may name itself (`storeNames`, N3), in the order a message
    -- lists them.
    CHOSEN_KINDS = table.freeze({ "world", "quarantine" }),
    -- The largest user id: twelve digits, two more than the ids Roblox gives today.
    LONGEST_USER_ID = 999999999999,
    -- What the erasure templates write in place of the user id, and the most templates an
    -- experience may declare (requirements, section 0).
    USER_ID_TOKEN = "{UserId}",
    MAX_ERASURE_TEMPLATES = 100,
    -- Between the kind and the key in the name of a record, "player/u1234567890".
    RECORD_SEPARATOR = "/",
    -- What separates the job id from the load count in a session id.
    SESSION_SEPARATOR = "#",
})
