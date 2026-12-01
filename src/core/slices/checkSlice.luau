-- Whether a new value of a slice may be kept: it passes the validator, it holds no buffer, a data
-- store would take it as it is, and its encoded size is under the slice's limit (requirement E7).
-- The refusal comes at the edit, not at the save. Returns nil, or the reason ("Invalid",
-- "TooLarge") and a detail.
--
-- The live value holds no buffer because table.freeze cannot freeze one: a buffer handed out could
-- be changed in place, unseen by the totals of A3, by the old value `changed` hands out, and by
-- the snapshot of a save. Binary data lives in an immutable string, and a codec stores it as a
-- buffer (codecs.bytes, the compact codec; docs/values.md).
local SliceTypes = require("./SliceTypes")
local containsBuffer = require("../../libraries/containsBuffer")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")

local function checkSlice(entry: SliceTypes.Entry, value: unknown): (SliceTypes.CheckRefusal?, string?)
    if not entry.validate(value) then
        return "Invalid", `the value of slice "{entry.key}" does not pass its validator`
    end
    if containsBuffer(value) then
        return "Invalid", `slice "{entry.key}" holds a buffer in its live value, which cannot be frozen`
    end
    local stored = value
    local encode = entry.encode
    if encode ~= nil then
        stored = encode(value)
    end
    local storable, problem = isStorable(stored, { refuseBuffers = entry.refuseBuffers })
    if not storable then
        return "Invalid", `slice "{entry.key}" holds {problem or "a value a data store refuses"}`
    end
    local bytes = measureBytes(stored, entry.encodeJson)
    if bytes > entry.maxBytes then
        return "TooLarge", `slice "{entry.key}" takes {bytes} bytes, over its {entry.maxBytes}`
    end
    return nil, nil
end

return checkSlice
