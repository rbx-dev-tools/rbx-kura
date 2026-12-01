-- Whether a migration a record lists, "<slice>/<name>", is one this build does not know for a
-- slice it declares (requirement S3): the record was written by a newer build. A migration of a
-- slice this build does not declare is not its business.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local migrationSlice = require("./migrationSlice")

local function isUnknownMigration(registry: SliceTypes.Registry, listed: string): boolean
    local key = migrationSlice(listed)
    local entry = if key ~= nil then registry.slices[key] else nil
    if key == nil or entry == nil then
        return false
    end
    local name = string.sub(listed, #key + #SliceFormat.MIGRATION_SEPARATOR + 1)
    for _, migration in entry.migrations do
        if migration.name == name then
            return false
        end
    end
    return true
end

return isUnknownMigration
