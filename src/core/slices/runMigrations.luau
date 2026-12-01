-- Runs, on a value of a slice, the migrations of that slice a record does not list yet, in the
-- order they were declared (requirement S2). The caller gives a copy: a migration may change what
-- it is given. Returns the migrated value and the names it ran, then the error of the migration
-- that failed, if one did.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")

local safeCall = require("../../libraries/safeCall")
local function runMigrations(
    entry: SliceTypes.Entry,
    value: unknown,
    listed: { [string]: boolean }
): (unknown, { string }, string?)
    local ran: { string } = {}
    local current = value
    for _, migration in entry.migrations do
        local name = entry.key .. SliceFormat.MIGRATION_SEPARATOR .. migration.name
        if not listed[name] then
            local migrated = safeCall(migration.up, current)
            if not migrated.ok then
                return nil, ran, `{name}: {migrated.failure.traceback}`
            end
            current = migrated.value
            table.insert(ran, name)
        end
    end
    return current, ran, nil
end

return runMigrations
