-- What a session will hold if it takes this record, or why it must not (design 10). Pure: it runs
-- inside write 1, on copies, and on a refusal nothing is written and no lock is taken.
--
-- A record that lists a migration this build does not know, for a slice this build declares, is
-- refused first, as "NewerData" (S3). The stored form of every slice the build reads is then
-- checked before any codec runs (`validateSerialized`, I6): a data store never wrote a form it
-- refuses, so such a slice is "Corrupt". The record migrations run next, on the stored form
-- (S6). Then, for each declared slice in order: decode, run the migrations the record does not
-- list, fill from the default, validate, and check the live value as an edit is checked
-- (`isStorable`), because `JSONDecode` keeps bytes that are not UTF-8.
--
-- One failed migration refuses the load with "MigrationFailed" (S2), and so does a slice that a
-- migration of this load produced and that its validator refuses (S5); a slice that does not decode
-- or validate otherwise refuses it with "Corrupt" (I4). A slice is never reset to its default.
-- Slices this build neither declares nor migrates are not looked at, nor are the migrations the
-- record lists for them.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local deepCopy = require("../../libraries/deepCopy")
local fillFromDefault = require("./fillFromDefault")
local isStorable = require("../../libraries/isStorable")
local runMigrations = require("./runMigrations")
local runRecordMigrations = require("./runRecordMigrations")
local traceProblem = require("../../libraries/traceProblem")
local validateSerialized = require("./validateSerialized")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return { ok = false, reason = reason, detail = detail, data = {}, migrations = {} }
end

-- Whether this build knows the migration of that name for that slice: one of its own, or a record
-- migration that touches it.
local function knows(registry: SliceTypes.Registry, key: string, migrationName: string): boolean
    for _, migration in registry.slices[key].migrations do
        if migration.name == migrationName then
            return true
        end
    end
    local moves: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, migration in moves do
        if
            migration.name == migrationName
            and (table.find(migration.reads, key) ~= nil or table.find(migration.writes, key) ~= nil)
        then
            return true
        end
    end
    return false
end

-- The keys whose stored form this build reads: the slices it declares and those its record
-- migrations read.
local function readKeys(registry: SliceTypes.Registry): { [string]: boolean }
    local keys: { [string]: boolean } = {}
    for key in registry.slices do
        keys[key] = true
    end
    local moves: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, migration in moves do
        for _, key in migration.reads do
            keys[key] = true
        end
    end
    return keys
end

local function prepareLoad(
    registry: SliceTypes.Registry,
    record: RecordTypes.Record,
    isStudio: boolean
): SliceTypes.Prepared
    local listed: { [string]: boolean } = {}
    for _, name in record.meta.migrations do
        listed[name] = true
        local at = string.find(name, SliceFormat.MIGRATION_SEPARATOR, 1, true)
        if at ~= nil then
            local key = string.sub(name, 1, at - 1)
            if registry.slices[key] ~= nil and not knows(registry, key, string.sub(name, at + 1)) then
                return refuse("NewerData", `the record lists the migration "{name}", which this build does not know`)
            end
        end
    end

    local slices: { [string]: unknown } = {}
    for key in readKeys(registry) do
        local stored = record.data[key]
        local problem = validateSerialized(stored)
        if problem ~= nil then
            return refuse("Corrupt", `slice "{key}" holds a stored form a data store refuses: {problem}`)
        end
        slices[key] = deepCopy(stored)
    end

    local ran: { string } = {}
    local removed, writtenBy, failed = runRecordMigrations(registry, slices, listed, ran)
    if failed ~= nil then
        return refuse("MigrationFailed", failed)
    end

    local data: { [string]: unknown } = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local value = slices[key]
        if value == nil then
            -- A slice the record never had starts from the default, already in the newest shape.
            local start = if isStudio and entry.studio ~= nil then entry.studio else entry.default
            data[key] = deepCopy(start)
            for _, migration in entry.migrations do
                local name = key .. SliceFormat.MIGRATION_SEPARATOR .. migration.name
                if not listed[name] then
                    table.insert(ran, name)
                end
            end
        else
            local decode = entry.decode
            if decode ~= nil then
                local decoded, result = xpcall(decode, traceProblem, value)
                if not decoded then
                    return refuse("Corrupt", `slice "{key}" does not decode: {tostring(result)}`)
                end
                value = result
            end
            local migrated, names, problem = runMigrations(entry, value, listed)
            if problem ~= nil then
                return refuse("MigrationFailed", problem)
            end
            value = fillFromDefault(migrated, entry.default)
            local checked, valid = xpcall(entry.validate, traceProblem, value)
            if not checked or valid ~= true then
                local last = names[#names] or writtenBy[key]
                local why = if checked then "" else `: it raised {tostring(valid)}`
                if last ~= nil then
                    return refuse(
                        "MigrationFailed",
                        `slice "{key}": its validator refuses what the migration "{last}" produced{why}`
                    )
                end
                return refuse("Corrupt", `slice "{key}" does not pass its validator{why}`)
            end
            local storable, notStorable = isStorable(value)
            if not storable then
                return refuse(
                    "Corrupt",
                    `slice "{key}" holds, once decoded, {notStorable or "a value a data store refuses"}`
                )
            end
            data[key] = value
            table.move(names, 1, #names, #ran + 1, ran)
        end
    end
    return { ok = true, data = data, migrations = ran, removed = if #removed > 0 then removed else nil }
end

return prepareLoad
