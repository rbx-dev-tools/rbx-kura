-- Whether a new value of a slice may be kept: it passes the validator, it holds no buffer, a data
-- store would take it as it is, and its encoded size is under the slice's limit (requirement E7).
-- The refusal comes at the edit, not at the save. Returns nil, or the reason ("Invalid",
-- "TooLarge") and a detail.
--
-- The live value holds no buffer because table.freeze cannot freeze one: a buffer handed out could
-- be changed in place, unseen by the totals of A3, by the old value `changed` hands out, and by
-- the snapshot of a save. Binary data lives in an immutable string, and a serializer stores it as a
-- buffer (serializers.bytes, the compact serializer; docs/values.md).
--
-- Only new tables are walked (design 19.4): a frozen table checked whole once is kept in the
-- slice's weak `checked` cache with its size, and a frozen table cannot have changed since. The
-- size of a slice with no serializer is the estimate (estimateBytes, never below what JSONEncode
-- writes) summed over new and known tables; only an estimate over the limit is measured again
-- with the engine's own encoder, so a refusal is never decided on the estimate alone. A slice
-- with a serializer is checked whole on its stored form, which the serializer makes new at every call.
--
-- With `whole`, or the option `validateEveryWrite` of the slice (always on in Studio and in tests),
-- the stored form is checked whole whatever the cache holds, as a load validates what it reads
-- (I6, design 20.4): its depth too, and the refusal gives the path of what is wrong, so a serializer
-- that writes a form the service refuses is found at the edit that caused it rather than at the
-- save.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local containsBuffer = require("../../libraries/containsBuffer")
local estimateBytes = require("../../libraries/estimateBytes")
local explainEngineValue = require("./explainEngineValue")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")

local function checkSlice(entry: SliceTypes.Entry, value: unknown, whole: boolean?): (SliceTypes.CheckRefusal?, string?)
    if not entry.validate(value) then
        local explain = entry.explain
        local problem = if explain ~= nil then explain(value) else nil
        local where = if problem ~= nil then ` ({problem})` else ""
        return "Invalid", `the value of slice "{entry.key}" does not pass its validator{where}`
    end
    local encode = entry.serialize
    local validateStored = whole == true or entry.validateEveryWrite
    local known = if encode == nil and not validateStored then entry.checked else nil
    if containsBuffer(value, known) then
        return "Invalid", `slice "{entry.key}" holds a buffer in its live value, which cannot be frozen`
    end
    local stored = if encode ~= nil then encode(value) else value
    local storable, problem = isStorable(stored, {
        known = known,
        heights = if known ~= nil then entry.heights else nil,
        located = validateStored,
        -- At every edit: a value nested too deep would fail every later save of the record (E7).
        maxDepth = SliceFormat.MAX_DEPTH,
    })
    if not storable then
        -- A Roblox value in a slice with no serializer gets a message that says what to write.
        local engine = if encode == nil then explainEngineValue(entry.key, value) else nil
        return "Invalid", engine or `slice "{entry.key}" holds {problem or "a value a data store refuses"}`
    end
    local bytes = if known ~= nil then estimateBytes(stored, known) else measureBytes(stored, entry.encodeJson)
    if bytes > entry.maxBytes and known ~= nil and entry.encodeJson ~= nil then
        bytes = measureBytes(stored, entry.encodeJson)
    end
    if bytes > entry.maxBytes then
        return "TooLarge", `slice "{entry.key}" takes {bytes} bytes, over its {entry.maxBytes}`
    end
    if type(value) == "table" then
        -- For the check of the whole record (`sliceBytes`).
        entry.sizes[value] = bytes
    end
    return nil, nil
end

return checkSlice
