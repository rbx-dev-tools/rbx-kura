-- Whether a new value of a slice may be kept: it passes the validator, a data store would take it
-- as it is, and its encoded size is under the slice's limit (requirement E7). The refusal comes
-- at the edit, not at the save. Returns nil, or the reason ("Invalid", "TooLarge") and a detail.
local SliceTypes = require("./SliceTypes")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")

local function checkSlice(entry: SliceTypes.Entry, value: unknown): (string?, string?)
    if not entry.validate(value) then
        return "Invalid", `the value of slice "{entry.key}" does not pass its validator`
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
