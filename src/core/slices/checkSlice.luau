-- Whether a new value of a slice may be kept: it passes the validator, it holds no buffer, a data
-- store would take it as it is, and its encoded size is under the slice's limit (requirement E7).
-- The refusal comes at the edit, not at the save. Returns nil, or the reason ("Invalid",
-- "TooLarge") and a detail.
--
-- The live value holds no buffer because table.freeze cannot freeze one: a buffer handed out could
-- be changed in place, unseen by the totals of A3, by the old value `changed` hands out, and by
-- the snapshot of a save. Binary data lives in an immutable string, and a codec stores it as a
-- buffer (codecs.bytes, the compact codec; docs/values.md).
--
-- Only new tables are walked (design 19.4): a frozen table checked whole once is kept in the
-- slice's weak `checked` cache with its size, and a frozen table cannot have changed since. The
-- size of a slice with no codec is the estimate (estimateBytes, never below what JSONEncode
-- writes) summed over new and known tables; only an estimate over the limit is measured again
-- with the engine's own encoder, so a refusal is never decided on the estimate alone. A slice
-- with a codec is checked whole on its stored form, which the codec makes new at every call.
local SliceTypes = require("./SliceTypes")
local containsBuffer = require("../../libraries/containsBuffer")
local estimateBytes = require("../../libraries/estimateBytes")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")

local function checkSlice(entry: SliceTypes.Entry, value: unknown): (SliceTypes.CheckRefusal?, string?)
    if not entry.validate(value) then
        return "Invalid", `the value of slice "{entry.key}" does not pass its validator`
    end
    local encode = entry.encode
    local known = if encode == nil then entry.checked else nil
    if containsBuffer(value, known) then
        return "Invalid", `slice "{entry.key}" holds a buffer in its live value, which cannot be frozen`
    end
    local stored = if encode ~= nil then encode(value) else value
    local storable, problem = isStorable(stored, { refuseBuffers = entry.refuseBuffers, known = known })
    if not storable then
        return "Invalid", `slice "{entry.key}" holds {problem or "a value a data store refuses"}`
    end
    local bytes = if known ~= nil then estimateBytes(stored, known) else measureBytes(stored, entry.encodeJson)
    if bytes > entry.maxBytes and known ~= nil and entry.encodeJson ~= nil then
        bytes = measureBytes(stored, entry.encodeJson)
    end
    if bytes > entry.maxBytes then
        return "TooLarge", `slice "{entry.key}" takes {bytes} bytes, over its {entry.maxBytes}`
    end
    return nil, nil
end

return checkSlice
