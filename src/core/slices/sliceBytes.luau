-- The size of the stored form of one value of a slice, in bytes, for the check of the whole
-- record at an edit (requirement E7, `recordRefusal`). `checkSlice` leaves the size it measured
-- of each value it accepted in `entry.sizes`; a value that did not come through it (one a load
-- read) is measured here, once, through its serializer when the slice has one. Sizes are kept by the
-- table that is the value: a value is never changed in place.
local SliceTypes = require("./SliceTypes")
local measureBytes = require("../../libraries/measureBytes")

local function sliceBytes(entry: SliceTypes.Entry, value: unknown): number
    if value == nil then
        return 0
    end
    local known = entry.sizes[value]
    if known ~= nil then
        return known
    end
    local encode = entry.serialize
    local bytes = measureBytes(if encode ~= nil then encode(value) else value, entry.encodeJson)
    if type(value) == "table" then
        entry.sizes[value] = bytes
    end
    return bytes
end

return sliceBytes
