-- Whether a migration a record lists, "<slice>/<name>", is one this build does not know for a
-- slice it declares (requirement S3): the record was written by a newer build. A migration of a
-- slice this build does not declare is not its business.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")

local function isUnknownMigration(registry: SliceTypes.Registry, listed: string): boolean
    local at = string.find(listed, SliceFormat.MIGRATION_SEPARATOR, 1, true)
    if at == nil then
        return false
    end
    local entry = registry.slices[string.sub(listed, 1, at - 1)]
    if entry == nil then
        return false
    end
    local name = string.sub(listed, at + 1)
    for _, migration in entry.migrations do
        if migration.name == name then
            return false
        end
    end
    return true
end

return isUnknownMigration
