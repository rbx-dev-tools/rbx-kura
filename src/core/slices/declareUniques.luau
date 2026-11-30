-- Declares how the unique items a slice holds are listed (requirement I1): dropping one is a value
-- exit. Declared on the handle of the slice, where Luau types `list` with no annotation (A16), once
-- and before the first load. Raises otherwise.
local SliceTypes = require("./SliceTypes")

local function declareUniques(entry: SliceTypes.Entry, list: (data: unknown) -> { [string]: boolean }, loaded: boolean)
    if entry.uniques ~= nil then
        error(`the uniques of slice "{entry.key}" are declared twice`, 0)
    elseif loaded then
        error(`the uniques of slice "{entry.key}" are declared after the first load`, 0)
    end
    entry.uniques = list
end

return declareUniques
