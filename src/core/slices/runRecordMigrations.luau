-- Runs the record migrations a record does not list yet (requirement S6, design 24.2), in the
-- order they were declared, on the stored form of the slices: before any codec and before the
-- migrations of each slice. `slices` is a copy the caller owns and is changed in place; `listed`
-- and `ran` too: each migration that runs, or that has nothing to move, is listed as
-- "<slice>/@<name>" for every slice it touches (the "@" keeps it apart from the steps of a slice), so a build that declares one of those slices and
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
-- A migration and its totals are game code: each runs through the yield check (A12).
--
-- Returns the keys to remove from the key at the next save, the last record migration that wrote
-- each slice, why the load is refused, if it is, and whether that is a yield.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local deepCopy = require("../../libraries/deepCopy")
local validateSerialized = require("./validateSerialized")

type RecordMigration = PlayerDataTypes.RecordMigration

local SEPARATOR = SliceFormat.MIGRATION_SEPARATOR
-- What a record migration is listed as under a slice.
local MOVE = SEPARATOR .. SliceFormat.RECORD_MIGRATION_PREFIX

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

local function measure(
    migration: RecordMigration,
    view: { [string]: unknown },
    detect: boolean
): ({ [string]: number }?, string?, boolean?)
    local measured: { [string]: number } = {}
    local totals: { [string]: (slices: { [string]: unknown }) -> number } = migration.totals or {}
    for name, total in totals do
        -- A copy for each, so a total that changes what it is given changes nothing else.
        local copy: { [string]: unknown } = {}
        for key, value in view do
            copy[key] = deepCopy(value)
        end
        local counted = callGame(detect, total, copy)
        if not counted.ok then
            local yielded = counted.failure.kind == "Yielded"
            local how = if yielded then "yielded" else "raised"
            return nil, `its total "{name}" {how} {counted.failure.traceback}`, yielded
        end
        local amount: unknown = counted.value
        if type(amount) ~= "number" or amount ~= amount then
            return nil, `its total "{name}" is not a number`, false
        end
        measured[name] = amount
    end
    return measured, nil, false
end

local function runRecordMigrations(
    registry: SliceTypes.Registry,
    slices: { [string]: unknown },
    listed: { [string]: boolean },
    ran: { string },
    detect: boolean
): ({ string }, { [string]: string }, string?, boolean?)
    local removed: { string } = {}
    local writtenBy: { [string]: string } = {}

    local function list(entry: string)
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
            done = done or listed[key .. MOVE .. migration.name] == true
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
            local totalsBefore, notCounted, yieldedBefore = measure(migration, before, detect)
            if totalsBefore == nil then
                return removed, writtenBy, `{failed}: {notCounted}`, yieldedBefore
            end
            local input: { [string]: unknown } = {}
            for _, key in migration.reads do
                input[key] = deepCopy(slices[key])
            end
            local moved = callGame(detect, migration.up, input)
            if not moved.ok then
                local yielded = moved.failure.kind == "Yielded"
                local how = if yielded then "yielded" else "raised"
                return removed, writtenBy, `{failed} {how} {moved.failure.traceback}`, yielded
            end
            local output = moved.value
            if type(output) ~= "table" then
                return removed, writtenBy, `{failed} returned no table`, false
            end
            local after: { [string]: unknown } = {}
            for key, value in output do
                if type(key) ~= "string" or table.find(migration.writes, key) == nil then
                    return removed,
                        writtenBy,
                        `{failed} wrote "{tostring(key)}", which it does not declare in writes`,
                        false
                end
                local problem = validateSerialized(value)
                if problem ~= nil then
                    return removed,
                        writtenBy,
                        `{failed} wrote slice "{key}" in a form a data store refuses: {problem}`,
                        false
                end
                after[key] = value
            end
            local totalsAfter, notCountedAfter, yieldedAfter = measure(migration, after, detect)
            if totalsAfter == nil then
                return removed, writtenBy, `{failed}: {notCountedAfter}`, yieldedAfter
            end
            local loses = migration.loses or {}
            for name, amount in totalsBefore do
                local now = totalsAfter[name]
                if now > amount then
                    return removed, writtenBy, `{failed} raises the total "{name}" from {amount} to {now}`, false
                elseif now < amount and not loses[name] then
                    return removed, writtenBy, `{failed} lowers the total "{name}" from {amount} to {now}`, false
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
                            list(key .. SEPARATOR .. step.name)
                        end
                    end
                end
            end
        end
        for _, key in touched do
            list(key .. MOVE .. migration.name)
        end
    end
    return removed, writtenBy, nil, false
end

return runRecordMigrations
