-- The key of the slice a listed migration belongs to: "<slice>/<name>" gives "<slice>", and a name
-- with no separator gives nil.
local SliceFormat = require("./SliceFormat")

local function migrationSlice(listed: string): string?
    local at = string.find(listed, SliceFormat.MIGRATION_SEPARATOR, 1, true)
    return if at == nil then nil else string.sub(listed, 1, at - 1)
end

return migrationSlice
