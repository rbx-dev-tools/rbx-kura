-- Constants of the key info conformance cases (docs/bench.md, "The data store conformance suite").
--
-- Documented, as read on create.roblox.com on 2026-12-11:
--   * "Error codes and limits" (cloud-services/data-stores/error-codes-and-limits): the metadata of
--     a key is limited to 50 characters per key name, 250 characters per value, and 300 characters
--     in all ("There's no limit to the total number of key-value pairs, but the total size can't
--     exceed 300 characters"). Error 511 AttributeSizeTooLarge: "Metadata attribute size exceeds X
--     limit", X dynamic. Error 512 UserIdLimitExceeded: "UserID size exceeds X limit", X not given.
--     Error 513 AttributeFormatError. Error 106 on that page is about the page size and the bounds
--     of an ordered data store, not about user ids.
--   * "Data stores" (cloud-services/data-stores): the third argument of SetAsync takes the user
--     ids, the fourth a DataStoreSetOptions with the metadata. No figure for either.
-- The "4 user ids" (error 106) and the "300 bytes" are from sert's simulation, which was only read
-- (docs/bench.md, "Reuse of sert's simulation", point 6). The documented unit is the character.
-- Nothing of this was measured yet: the cases only record what the service answers.
return table.freeze({
    -- How many user ids a write carries. 4 is sert's limit, 5 the first refusal it claims; 8 shows
    -- whether the limit is anywhere near. The ids are made up (the shape of a real one).
    USER_ID_COUNTS = table.freeze({ 1, 4, 5, 8 }),
    FIRST_USER_ID = 1234567891,
    -- Metadata written as this many pairs, a one character key ("a", "b", "c") and a value each,
    -- so a total of N characters is 3 keys and N - 3 characters of values.
    PAIRS = 3,
    -- Totals of characters (keys and values) to write on every route: well under the documented
    -- limit, the points that tell whether the keys count (300) or the values only (303) and whether
    -- the JSON of the metadata is what counts (anything under 300), and well over.
    TOTALS = table.freeze({ 20, 250, 290, 299, 300, 301, 303, 304, 310, 600 }),
    -- The totals also written through UpdateAsync, to see whether both routes agree.
    UPDATE_TOTALS = table.freeze({ 300, 301, 303 }),
    -- One pair whose value is this long, around the documented 250 characters of a value.
    VALUE_LENGTHS = table.freeze({ 250, 251 }),
    -- Totals written with a two byte character (U+00E9), to tell characters from bytes: the
    -- documented limit counts characters, sert's counts bytes. 150 characters are about 300 bytes.
    TWO_BYTE_TOTALS = table.freeze({ 150, 300 }),
    TWO_BYTE_CHARACTER = "\u{E9}",
    ONE_BYTE_CHARACTER = "x",
    -- The documented limit, in characters, for the summary of the notes.
    DOCUMENTED_TOTAL = 300,
    DOCUMENTED_VALUE = 250,
    SERT_USER_IDS = 4,
})
