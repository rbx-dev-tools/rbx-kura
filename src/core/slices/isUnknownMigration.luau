-- Whether a migration a record lists, "<slice>/<name>", is one this build does not know for a
-- slice it declares (requirement S3): the record was written by a newer build. A migration of a
-- slice this build does not declare is not its business. A build knows the migrations its slice
-- declares, and the record migrations that touch the slice, which are listed under it (S6).
local PlayerDataTypes = require("../../PlayerDataTypes")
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
    local prefix = SliceFormat.RECORD_MIGRATION_PREFIX
    if string.sub(name, 1, #prefix) ~= prefix then
        for _, migration in entry.migrations do
            if migration.name == name then
                return false
            end
        end
        return true
    end
    local moves: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, migration in moves do
        if
            prefix .. migration.name == name
            and (table.find(migration.reads, key) ~= nil or table.find(migration.writes, key) ~= nil)
        then
            return false
        end
    end
    return true
end

return isUnknownMigration
