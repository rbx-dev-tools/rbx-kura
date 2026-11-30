-- Limits of the slices (design 5.2).
return table.freeze({
    -- The largest encoded size of a slice that declares none, in bytes (E7).
    SLICE_MAX_BYTES = 262144,
    -- Of the 4 MB of a key.
    RECORD_WARN_BYTES = 1048576,
    RECORD_MAX_BYTES = 3145728,
    -- What separates the slice key from the migration name in the list a record keeps.
    MIGRATION_SEPARATOR = "/",
})
