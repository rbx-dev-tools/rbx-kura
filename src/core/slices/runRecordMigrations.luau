-- Runs the record migrations a record does not list yet (requirement S6, design 24.2), in the
-- order they were declared, on the stored form of the slices: before any codec and before the
-- migrations of each slice. `slices` is a copy the caller owns and is changed in place; `listed`
-- and `ran` too: each migration that runs, or that has nothing to move, is listed as
-- "<slice>/<name>" for every slice it touches, so a build that declares one of those slices and
-- not the migration refuses the record before taking the lock (S3).
--
-- A written slice that was not read takes over the history of the slices read: a migration it
-- declares runs only when none of them lists it, so a rename does not run again what already ran
-- under the old key.
--
-- The declared totals are measured on the slices touched, before and after: a total that changes
-- refuses the load, unless the migration declares it may lower it. A record migration moves value
-- and never creates it.
--
-- Returns the keys to remove from the key at the next save, the last record migration that wrote
-- each slice, and why the load is refused, if it is.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local deepCopy = require("../../libraries/deepCopy")
local traceProblem = require("../../libraries/traceProblem")
local validateSerialized = require("./validateSerialized")

type RecordMigration = PlayerDataTypes.RecordMigration

local SEPARATOR = SliceFormat.MIGRATION_SEPARATOR

-- Every slice a migration touches, reads first, each once.
local function touchedBy(migration: RecordMigration): { string }
    local keys: { string } = table.clone(migration.reads)
    for _, key in migration.writes do
        if table.find(keys, key) == nil then
            table.insert(keys, key)
        end
    end
    return keys
end

local function measure(migration: RecordMigration, view: { [string]: unknown }): ({ [string]: number }?, string?)
    local measured: { [string]: number } = {}
    local totals: { [string]: (slices: { [string]: unknown }) -> number } = migration.totals or {}
    for name, total in totals do
        -- A copy for each, so a total that changes what it is given changes nothing else.
        local copy: { [string]: unknown } = {}
        for key, value in view do
            copy[key] = deepCopy(value)
        end
        local ok, amount = xpcall(total, traceProblem, copy)
        if not ok then
            return nil, `its total "{name}" raised {tostring(amount)}`
        elseif type(amount) ~= "number" or amount ~= amount then
            return nil, `its total "{name}" is not a number`
        end
        measured[name] = amount
    end
    return measured, nil
end

local function runRecordMigrations(
    registry: SliceTypes.Registry,
    slices: { [string]: unknown },
    listed: { [string]: boolean },
    ran: { string }
): ({ string }, { [string]: string }, string?)
    local removed: { string } = {}
    local writtenBy: { [string]: string } = {}

    local function list(key: string, name: string)
        local entry = key .. SEPARATOR .. name
        if not listed[entry] then
            listed[entry] = true
            table.insert(ran, entry)
        end
    end

    local moves: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, migration in moves do
        local touched = touchedBy(migration)
        local done, present = false, false
        for _, key in touched do
            done = done or listed[key .. SEPARATOR .. migration.name] == true
        end
        for _, key in migration.reads do
            present = present or slices[key] ~= nil
        end
        if done then
            continue
        end
        local failed = `record migration "{migration.name}"`
        if present then
            local before: { [string]: unknown } = {}
            for _, key in touched do
                before[key] = slices[key]
            end
            local totalsBefore, notCounted = measure(migration, before)
            if totalsBefore == nil then
                return removed, writtenBy, `{failed}: {notCounted}`
            end
            local input: { [string]: unknown } = {}
            for _, key in migration.reads do
                input[key] = deepCopy(slices[key])
            end
            local ok, output = xpcall(migration.up, traceProblem, input)
            if not ok then
                return removed, writtenBy, `{failed} raised {tostring(output)}`
            elseif type(output) ~= "table" then
                return removed, writtenBy, `{failed} returned no table`
            end
            local after: { [string]: unknown } = {}
            for key, value in output do
                if type(key) ~= "string" or table.find(migration.writes, key) == nil then
                    return removed, writtenBy, `{failed} wrote "{tostring(key)}", which it does not declare in writes`
                end
                local problem = validateSerialized(value)
                if problem ~= nil then
                    return removed, writtenBy, `{failed} wrote slice "{key}" in a form a data store refuses: {problem}`
                end
                after[key] = value
            end
            local totalsAfter, notCountedAfter = measure(migration, after)
            if totalsAfter == nil then
                return removed, writtenBy, `{failed}: {notCountedAfter}`
            end
            local loses = migration.loses or {}
            for name, amount in totalsBefore do
                local now = totalsAfter[name]
                if now > amount then
                    return removed, writtenBy, `{failed} raises the total "{name}" from {amount} to {now}`
                elseif now < amount and not loses[name] then
                    return removed, writtenBy, `{failed} lowers the total "{name}" from {amount} to {now}`
                end
            end
            for _, key in touched do
                if slices[key] ~= nil and after[key] == nil then
                    table.insert(removed, key)
                end
                slices[key] = after[key]
            end
            for _, key in migration.writes do
                writtenBy[key] = migration.name
            end
        end
        for _, key in migration.writes do
            if table.find(migration.reads, key) == nil then
                local entry = registry.slices[key]
                local steps: { PlayerDataTypes.Migration } = if entry then entry.migrations else {}
                for _, step in steps do
                    for _, read in migration.reads do
                        if listed[read .. SEPARATOR .. step.name] then
                            list(key, step.name)
                        end
                    end
                end
            end
        end
        for _, key in touched do
            list(key, migration.name)
        end
    end
    return removed, writtenBy, nil
end

return runRecordMigrations
