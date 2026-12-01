-- Runs, on a value of a slice, the migrations of that slice a record does not list yet, in the
-- order they were declared (requirement S2). The caller gives a copy: a migration may change what
-- it is given. Each runs through the yield check (A12). Returns the migrated value and the names it
-- ran, then the error of the migration that failed, if one did, and whether it failed by yielding.
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")

local function runMigrations(
    entry: SliceTypes.Entry,
    value: unknown,
    listed: { [string]: boolean },
    detectYields: boolean
): (unknown, { string }, string?, boolean)
    local ran: { string } = {}
    local current = value
    for _, migration in entry.migrations do
        local name = entry.key .. SliceFormat.MIGRATION_SEPARATOR .. migration.name
        if not listed[name] then
            local migrated = callGame(detectYields, migration.up, current)
            if not migrated.ok then
                return nil, ran, `{name}: {migrated.failure.traceback}`, migrated.failure.kind == "Yielded"
            end
            current = migrated.value
            table.insert(ran, name)
        end
    end
    return current, ran, nil, false
end

return runMigrations
