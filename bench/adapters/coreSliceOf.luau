-- The stored game slice of a record of the core, given the record's `data`: under its first key, or
-- under the one a build that renames it moved it to (CoreAdapterFormat). The second result is true
-- when both keys hold a value: a rename that copied instead of moving, which doubles the player's
-- value.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local asTable = require("../../src/libraries/asTable")

local function coreSliceOf(data: unknown): (unknown, boolean)
    local slices = asTable(data)
    if slices == nil then
        return nil, false
    end
    local first, renamed = slices[CoreAdapterFormat.SLICE_KEY], slices[CoreAdapterFormat.RENAMED_SLICE_KEY]
    if renamed ~= nil then
        return renamed, first ~= nil
    end
    return first, false
end

return coreSliceOf
