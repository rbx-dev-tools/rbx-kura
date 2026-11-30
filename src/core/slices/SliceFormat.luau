-- Limits of the slices (design 5.2).
return table.freeze({
    -- The largest encoded size of a slice that declares none, in bytes (E7).
    SLICE_MAX_BYTES = 262144,
    -- Of the 4 MB of a key.
    RECORD_WARN_BYTES = 1048576,
    RECORD_MAX_BYTES = 3145728,
    -- What separates the slice key from the migration name in the list a record keeps.
    MIGRATION_SEPARATOR = "/",
    -- How many tables deep the stored form of a slice may nest (I6, E7): far under the 400 levels a
    -- data store accepts (requirements, section 0), so a slice is refused by the library long
    -- before the service would refuse its record.
    MAX_DEPTH = 100,
})
