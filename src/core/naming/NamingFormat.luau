-- Constants of the naming function (design 11.7).

-- How each environment is written in a store name. Typed as a map: it is indexed by a name only
-- known at run time.
local ENVIRONMENT_NAMES: { [string]: string } = {
    production = "prod",
    staging = "staging",
    test = "test",
    studio = "studio",
}
table.freeze(ENVIRONMENT_NAMES)

return table.freeze({
    SEPARATOR = ".",
    -- A data store name and a key name hold 50 characters at most.
    MAX_STORE_LENGTH = 50,
    MAX_KEY_LENGTH = 50,
    ENVIRONMENT_NAMES = ENVIRONMENT_NAMES,
    VERSION_PREFIX = "v",
    PLACE_PREFIX = "p",
    RUN_PREFIX = "r",
    PLAYER_PREFIX = "u",
    TESTER_PREFIX = "t",
    WORLD_PREFIX = "w",
    -- What a part of a name may hold: letters, digits, underscores and dashes, never a separator.
    PART_PATTERN = "^[%w_%-]+$",
    -- The store kinds of the core.
    PLAYER_KIND = "player",
    WORLD_KIND = "world",
    QUARANTINE_KIND = "quarantine",
    -- The store of one player's other records, slots and member records (N7): its name ends with
    -- the user id, so one data store template names every such store (N6).
    OWN_KIND = "own",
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
    -- The manifest lives in one fixed store per game, whatever the environment and the version.
    MANIFEST_KIND = "manifest",
    MANIFEST_KEY = "manifest",
    MANIFEST_FORMAT = 1,
    -- Between two tries of the manifest check when the store cannot be reached, in seconds.
    MANIFEST_RETRY_SECONDS = table.freeze({ 2, 4, 8, 16 }),
    MANIFEST_RETRY_LAST_SECONDS = 30,
    MANIFEST_RETRY_JITTER = 0.25,
    -- What separates the job id from the load count in a session id.
    SESSION_SEPARATOR = "#",
})
