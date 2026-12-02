-- Constants of the naming function (design 11.7).

return table.freeze({
    SEPARATOR = ".",
    -- A data store name and a key name hold 50 characters at most.
    MAX_STORE_LENGTH = 50,
    MAX_KEY_LENGTH = 50,
    PLAYER_PREFIX = "u",
    TESTER_PREFIX = "t",
    WORLD_PREFIX = "w",
    -- What a part of a name may hold: letters, digits, underscores and dashes, never a separator.
    PART_PATTERN = "^[%w_%-]+$",
    -- The store kinds of the core. The main kind, players, is stored under the store name itself;
    -- every other kind under `<storeName>.<kind>`.
    PLAYER_KIND = "player",
    WORLD_KIND = "world",
    QUARANTINE_KIND = "quarantine",
    -- The store of one player's other records, slots and member records (N7): its name ends with
    -- the user id, so one data store template names every such store (N6).
    OWN_KIND = "own",
    -- The kinds whose store a game may name itself (`storeNames`, N3), in the order a message
    -- lists them.
    CHOSEN_KINDS = table.freeze({ "world", "quarantine", "own" }),
    SLOT_PREFIX = "s",
    -- The kinds written before the separator of the id of a slot or a member record (N7).
    SLOT_KIND = "slot",
    MEMBER_KIND = "member",
    -- The largest user id a store name must leave room for, checked when an instance declares
    -- kinds (N7): twelve digits, two more than the ids Roblox gives today.
    LONGEST_USER_ID = 999999999999,
    -- What the erasure templates write in place of the user id, and the most templates an
    -- experience may declare (requirements, section 0).
    USER_ID_TOKEN = "{UserId}",
    MAX_ERASURE_TEMPLATES = 100,
    -- Between the kind and the key in the name of a record, "player/u1234567890".
    RECORD_SEPARATOR = "/",
    -- The manifest lives in one fixed store, whatever the store names of the game (N5): a reset is
    -- a new store name, and the manifest is what remembers the old one.
    MANIFEST_KIND = "manifest",
    MANIFEST_STORE = "kura.manifest",
    MANIFEST_KEY = "manifest",
    MANIFEST_FORMAT = 1,
    -- Between two tries of the manifest check when the store cannot be reached, in seconds.
    MANIFEST_RETRY_SECONDS = table.freeze({ 2, 4, 8, 16 }),
    MANIFEST_RETRY_LAST_SECONDS = 30,
    MANIFEST_RETRY_JITTER = 0.25,
    -- What separates the job id from the load count in a session id.
    SESSION_SEPARATOR = "#",
})
