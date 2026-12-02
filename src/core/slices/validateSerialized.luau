-- Whether a value is a stored form this library can have written (requirement I6, design 22): what
-- a slice may be between `JSONDecode` and its serializer, and between its serializer and `JSONEncode`. Only
-- nil, booleans, finite numbers, strings that are valid UTF-8, buffers, arrays with no holes and
-- maps whose keys are strings of valid UTF-8, nested at most `SliceFormat.MAX_DEPTH` tables deep,
-- and no table that contains itself. The rules are those of `isStorable`, the one walk of the
-- library over what a data store takes; this is that walk with the depth of a stored form and the
-- path of what is wrong.
--
-- It runs on what a load read, before any serializer, because `JSONDecode` keeps bytes that are not
-- UTF-8 (requirements, section 0): such a string would make the next save raise. Pure, and it never
-- changes what it is given. Returns nil, or what is wrong and where, as a path from the root of the
-- value (`items[3].name: a string that is not valid UTF-8`).
local SliceFormat = require("./SliceFormat")
local isStorable = require("../../libraries/isStorable")

local function validateSerialized(stored: unknown): string?
    if stored == nil then
        return nil
    end
    local _, problem = isStorable(stored, { located = true, maxDepth = SliceFormat.MAX_DEPTH })
    return problem
end

return validateSerialized
