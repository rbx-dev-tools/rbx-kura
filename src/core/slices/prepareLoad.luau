-- What a session will hold if it takes this record, or why it must not (design 10). Pure: it runs
-- inside write 1, on copies, and on a refusal nothing is written and no lock is taken.
--
-- A record that lists a migration this build does not know, for a slice this build declares, is
-- refused first, as "NewerData" (S3). Then, for each declared slice in order: decode, run the
-- migrations the record does not list, fill from the default, validate. One failed migration
-- refuses the load with "MigrationFailed" (S2); a slice that does not decode or validate refuses
-- it with "Corrupt" (I4), as does one whose live value would hold a buffer (checkSlice). A slice is
-- never reset to its default. Slices this build does not declare are not looked at, nor are the
-- migrations the record lists for them.
local RecordTypes = require("../record/RecordTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local containsBuffer = require("../../libraries/containsBuffer")
local deepCopy = require("../../libraries/deepCopy")
local fillFromDefault = require("./fillFromDefault")
local runMigrations = require("./runMigrations")
local traceProblem = require("../../libraries/traceProblem")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return { ok = false, reason = reason, detail = detail, data = {}, migrations = {} }
end

local function knows(entry: SliceTypes.Entry, migrationName: string): boolean
    for _, migration in entry.migrations do
        if migration.name == migrationName then
            return true
        end
    end
    return false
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
            local entry = registry.slices[string.sub(name, 1, at - 1)]
            if entry ~= nil and not knows(entry, string.sub(name, at + 1)) then
                return refuse("NewerData", `the record lists the migration "{name}", which this build does not know`)
            end
        end
    end

    local data: { [string]: unknown } = {}
    local ran: { string } = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local stored = record.data[key]
        if stored == nil then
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
            local value = deepCopy(stored)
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
            local ran_ok, valid = xpcall(entry.validate, traceProblem, value)
            if not ran_ok then
                return refuse("Corrupt", `slice "{key}" raised in its validator: {tostring(valid)}`)
            elseif valid ~= true then
                return refuse("Corrupt", `slice "{key}" does not pass its validator`)
            end
            if containsBuffer(value) then
                -- A live value holds no buffer (checkSlice): a migration of the game turns one into
                -- what the slice holds now, such as a string for codecs.bytes.
                return refuse("Corrupt", `slice "{key}" holds a buffer in its live value`)
            end
            data[key] = value
            table.move(names, 1, #names, #ran + 1, ran)
        end
    end
    return { ok = true, data = data, migrations = ran }
end

return prepareLoad
