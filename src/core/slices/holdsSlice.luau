-- Whether a record of `recordKind` holds a slice declared for `sliceKind` (N7): a slice declared
-- with no kind is held by profiles and world records, as every slice was before version 8; one
-- declared for a kind is held by the records of that kind only.
local NamingTypes = require("../naming/NamingTypes")

local function holdsSlice(sliceKind: NamingTypes.RecordKind?, recordKind: NamingTypes.RecordKind): boolean
    if sliceKind == nil then
        return recordKind == "player" or recordKind == "world"
    end
    return sliceKind == recordKind
end

return holdsSlice
