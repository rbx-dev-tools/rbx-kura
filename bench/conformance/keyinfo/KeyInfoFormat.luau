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
-- (docs/bench.md, "Reuse of sert's simulation", point 6).
--
-- Measured by run gh-48784768877 (requirements, section 0): 4 user ids accepted, 5 and 8 refused
-- with error 512 by both routes; metadata of 250 characters accepted, 290 and every larger total
-- refused with error 511, which names 300 bytes; one pair with a value of 251 characters accepted;
-- 150 characters of a two byte character (297 bytes of keys and values) refused. The cases assert
-- these; the probes between 250 and 290 that the run did not have were only noted.
--
-- Run gh-48810381598 placed the limit between them: 279 and 280 characters in 3 pairs accepted,
-- 281 and 282 refused with error 511. As JSON (`{"a":"...","b":"...","c":"..."}`, 19 bytes more
-- than keys and values) that is 299 bytes accepted and 300 refused: the 300 bytes the error names
-- are refused, not only what exceeds them. The case now asserts every total.
return table.freeze({
    -- How many user ids a write carries: 4 is the limit measured, 5 the first refusal; 8 is well
    -- past it. The ids are made up (the shape of a real one).
    USER_ID_COUNTS = table.freeze({ 1, 4, 5, 8 }),
    FIRST_USER_ID = 1234567891,
    -- Metadata written as this many pairs, a one character key ("a", "b", "c") and a value each,
    -- so a total of N characters is 3 keys and N - 3 characters of values.
    PAIRS = 3,
    -- Totals of characters (keys and values) to write on every route: well under the documented
    -- limit, the points that tell whether the keys count (300) or the values only (303) and whether
    -- the JSON of the metadata is what counts (anything under 300), and well over. 279 to 282 were
    -- added after run gh-48784768877: if the JSON of the metadata is what counts (19 bytes more
    -- than keys and values for 3 pairs), they are 298 to 301 bytes, and the next run tells where
    -- between 250 and 290 the limit falls.
    TOTALS = table.freeze({ 20, 250, 279, 280, 281, 282, 290, 299, 300, 301, 303, 304, 310, 600 }),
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
    -- Measured by run gh-48784768877, the most user ids a key takes, and by run gh-48810381598,
    -- the largest total of characters accepted and the smallest refused, in 3 pairs (299 and 300
    -- bytes as JSON).
    MEASURED_USER_IDS = 4,
    MEASURED_ACCEPTED_TOTAL = 280,
    MEASURED_REFUSED_TOTAL = 281,
})
