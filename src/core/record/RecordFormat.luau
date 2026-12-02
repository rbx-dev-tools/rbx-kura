-- Constants of the record format (design 4).

-- The fields of `meta` the core owns. Every other field is a zone: of a plug-in when one declares
-- it, carried through unchanged otherwise. Typed as a map: it is indexed by any field name.
local CORE_FIELDS: { [string]: boolean } = {
    owner = true,
    lastSession = true,
    release = true,
    versions = true,
    serializers = true,
    written = true,
    erased = true,
}
table.freeze(CORE_FIELDS)

return table.freeze({
    -- The format number every record carries. A record with a higher one was written by a newer
    -- library and is refused before the lock. Format 2 (design 30.1) keeps one migration version
    -- and one serializer version per slice; a record of format 1, which listed migration names, is
    -- refused as corrupt: stores are wiped before release, with no conversion (design 30.9).
    FORMAT = 2,
    CORE_FIELDS = CORE_FIELDS,
    -- The zone the core keeps its count of sessions in (A31, design 32.2): a zone, so every
    -- writer, a build older than it included, carries it as it is. No plug-in may claim it.
    CLOCK_ZONE = "clock",
    -- The zone of the visit the slices of a record started from their defaults in, under
    -- `freshOnJoin` (design 35.4). A zone, carried by every writer as it is.
    FRESH_ZONE = "fresh",
    -- How long the value of a slice from before a migration is kept (S3). Not used by the core
    -- yet: the two-step activation waits for the switches module.
    PREMIGRATION_KEEP_DAYS = 14,
})
