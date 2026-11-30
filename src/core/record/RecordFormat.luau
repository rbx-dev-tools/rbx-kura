-- Constants of the record format (design 4).

-- The fields of `meta` the core owns. Every other field is a zone: of a plug-in when one declares
-- it, carried through unchanged otherwise. Typed as a map: it is indexed by any field name.
local CORE_FIELDS: { [string]: boolean } = {
    owner = true,
    lastSession = true,
    release = true,
    migrations = true,
    written = true,
    erased = true,
}
table.freeze(CORE_FIELDS)

return table.freeze({
    -- The format number every record carries. A record with a higher one was written by a newer
    -- library and is refused before the lock.
    FORMAT = 1,
    CORE_FIELDS = CORE_FIELDS,
    -- How long the value of a slice from before a migration is kept (S3). Not used by the core
    -- yet: the two-step activation waits for the switches module.
    PREMIGRATION_KEEP_DAYS = 14,
})
