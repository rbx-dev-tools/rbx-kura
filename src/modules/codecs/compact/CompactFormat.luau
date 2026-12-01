-- Constants of the compact form: a storable value packed into one buffer (packValue).
--
-- The buffer starts with VERSION. Each value starts with a tag byte:
--
--   FALSE, TRUE
--   SMALL_BASE + n            an integer n from 0 to SMALL_COUNT - 1, in the tag itself
--   POSITIVE, NEGATIVE        an integer up to 2^53 in magnitude, then its magnitude as a varint
--   FLOAT32                   a number that a 32-bit float holds exactly, in 4 bytes
--   FLOAT64                   any other finite number, in 8 bytes
--   STRING                    then a string token
--   ARRAY                     then the count as a varint, then each element
--   MAP                       then the count as a varint, then each key (a string token) and value
--   BUFFER                    then the length as a varint, then the bytes
--
-- A varint is 7 bits per byte, low bits first, the high bit set on every byte but the last. A
-- string token is a varint x: an even x is a new string of x / 2 bytes that follow; an odd x is
-- the string numbered (x - 1) / 2 among the strings seen so far that were at least
-- INTERN_MIN_BYTES long, so a repeated key or name costs one or two bytes.

return table.freeze({
    VERSION = 1,
    FALSE = 0,
    TRUE = 1,
    POSITIVE = 2,
    NEGATIVE = 3,
    FLOAT32 = 4,
    FLOAT64 = 5,
    STRING = 6,
    ARRAY = 7,
    MAP = 8,
    BUFFER = 9,
    SMALL_BASE = 10,
    SMALL_COUNT = 246,
    -- The largest magnitude written as an integer: beyond it a double no longer holds every integer.
    MAX_INTEGER = 2 ^ 53,
    INTERN_MIN_BYTES = 3,
    -- Nesting deeper than this is refused on both sides: a stored value never needs it, and a
    -- corrupt buffer must not exhaust the stack.
    MAX_DEPTH = 100,
    -- The first size of the buffer a value is packed into; it doubles as needed.
    START_BYTES = 256,
})
