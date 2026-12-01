-- Limits of the slices (design 5.2).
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
    -- What separates the slice key from the migration name in the list a record keeps.
    MIGRATION_SEPARATOR = "/",
    -- What a record migration puts in front of its name in that list, "<slice>/@<name>": a
    -- namespace of its own, so a step of a slice with the same name, declared or left in a record
    -- by an older build, is never taken for it. No migration of a slice may start with it.
    RECORD_MIGRATION_PREFIX = "@",
    -- How many tables deep the stored form of a slice may nest (I6, E7): far under the 400 levels a
    -- data store accepts (requirements, section 0), so a slice is refused by the library long
    -- before the service would refuse its record.
    MAX_DEPTH = 100,
})
