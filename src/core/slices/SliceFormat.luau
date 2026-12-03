-- Limits of the slices (design 5.2).
local ENGINE_HINTS: { [string]: string } = {
    Vector3 = "Keep numbers ({ x = 1, y = 2, z = 3 })",
    Vector2 = "Keep numbers ({ x = 1, y = 2 })",
    Color3 = "Keep numbers ({ r = 1, g = 0.5, b = 0 })",
    EnumItem = "Keep its Name, a string",
}
table.freeze(ENGINE_HINTS)

return table.freeze({
    -- The largest encoded size of a slice that declares none, in bytes (E7).
    SLICE_MAX_BYTES = 262144,
    -- Of the 4 MiB of a key (E7). Over the first a record is reported, and so is the average of a
    -- server: storage is billed past 1 MB a player. Over the second an edit that makes its slice
    -- larger is refused: the declared slices of a record may take 3 MiB together, which leaves a
    -- mebibyte to the zones of the plug-ins and to the slices of other builds.
    RECORD_WARN_BYTES = 1048576,
    RECORD_MAX_BYTES = 3145728,
    -- What the JSON of an object adds around the value of a field: two quotes, a colon and a comma.
    FIELD_BYTES = 4,
    -- What the service refuses: a value whose JSON is this long. Measured on the real service,
    -- 4,194,303 bytes are accepted and 4,194,304 refused (requirements, section 0). A save whose
    -- record would reach it is not sent.
    VALUE_LIMIT_BYTES = 4194304,
    -- The label a move reads a slice that left the game after (design 30.11, item 4): no step of a
    -- slice may use it.
    RETIRED_LABEL = "retired",
    -- How many tables deep the stored form of a slice may nest (I6, E7): far under the 400 levels a
    -- data store accepts (requirements, section 0), so a slice is refused by the library long
    -- before the service would refuse its record.
    MAX_DEPTH = 100,
    -- What a load refused as "MissingField" says after naming the slice and the path (A2).
    MISSING_FIELD_FIXES = "The stored record lacks a field the default has, and nothing was written. Fix it one of two ways: "
        .. 'add reconcile = true to the slice, as in store.slice({ key = "settings", default = DEFAULT, reconcile = true }); '
        .. "or add a migration step that sets the field, as in migrations = { { up = function(old) old.audio.sfx = true return old end } }",
    -- The switch of a pair of versions of a slice is `<prefix>.<slice>.serializer<c>.v<m>` (design 30.5):
    -- a tool turns it on once every server of the universe runs the build that writes the pair.
    PAIR_SWITCH_PREFIX = "schema",
    -- Counted when a save could not write a slice in its older pair (a `down` or an older serializer
    -- entry that failed) and wrote its newest pair instead.
    COUNT_DOWN_FAILED = "slices.down.failed",
    -- How a refused Roblox value of a slice with no serializer can be kept instead, by `typeof`
    -- name (explainEngineValue); a datatype not listed gets ENGINE_HINT.
    ENGINE_HINTS = ENGINE_HINTS,
    ENGINE_HINT = "Keep numbers and strings",
    ENGINE_SERIALIZER = "give the slice serializer = { serialize = function(value) ... end, deserialize = function(stored) ... end }",
    ENGINE_INSTANCE = "save its name or an id, not the Instance",
})
