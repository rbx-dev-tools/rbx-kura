-- Whether a new value of a slice may be kept: it passes the validator, a data store would take it
-- as it is, and its encoded size is under the slice's limit (requirement E7). The refusal comes
-- at the edit, not at the save. Returns nil, or the reason ("Invalid", "TooLarge") and a detail.
--
-- With `validateStored` (the option `validateEveryWrite`, always on in Studio), the stored form the
-- codec makes is also validated as a load validates what it reads (I6, design 20.4): its depth and
-- every rule of `validateSerialized`, with the path of what is wrong, so a codec that writes a form
-- the service refuses is found at the edit that caused it rather than at the save.
local SliceTypes = require("./SliceTypes")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")
local validateSerialized = require("./validateSerialized")

local function checkSlice(entry: SliceTypes.Entry, value: unknown, validateStored: boolean?): (string?, string?)
    if not entry.validate(value) then
        return "Invalid", `the value of slice "{entry.key}" does not pass its validator`
    end
    local stored = value
    local encode = entry.encode
    if encode ~= nil then
        stored = encode(value)
    end
    local storable, problem = isStorable(stored)
    if not storable then
        return "Invalid", `slice "{entry.key}" holds {problem or "a value a data store refuses"}`
    end
    if validateStored then
        local refused = validateSerialized(stored)
        if refused ~= nil then
            return "Invalid", `slice "{entry.key}" has a stored form a data store refuses: {refused}`
        end
    end
    local bytes = measureBytes(stored)
    if bytes > entry.maxBytes then
        return "TooLarge", `slice "{entry.key}" takes {bytes} bytes, over its {entry.maxBytes}`
    end
    return nil, nil
end

return checkSlice
