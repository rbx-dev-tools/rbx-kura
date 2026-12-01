-- What a session will hold if it takes this record, or why it must not (design 10). Pure: it runs
-- inside write 1, on copies, and on a refusal nothing is written and no lock is taken.
--
-- A record that lists a migration this build does not know, for a slice this build declares, is
-- refused first, as "NewerData" (S3). Then, for each declared slice in order: decode, run the
-- migrations the record does not list, fill from the default, validate. One failed migration
-- refuses the load with "MigrationFailed" (S2); a slice that does not decode or validate refuses
-- it with "Corrupt" (I4), as does one whose live value would hold a buffer (checkSlice). A slice is
-- never reset to its default. Slices this build does not declare are not looked at, nor are the
-- migrations the record lists for them. A codec, a migration or a validator that yields refuses
-- the load with "Yielded" (A12).
local RecordTypes = require("../record/RecordTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local containsBuffer = require("../../libraries/containsBuffer")
local deepCopy = require("../../libraries/deepCopy")
local fillFromDefault = require("./fillFromDefault")
local isUnknownMigration = require("./isUnknownMigration")
local runMigrations = require("./runMigrations")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return { ok = false, reason = reason, detail = detail, data = {}, migrations = {} }
end

local function prepareLoad(
    registry: SliceTypes.Registry,
    record: RecordTypes.Record,
    isStudio: boolean
): SliceTypes.Prepared
    local listed: { [string]: boolean } = {}
    for _, name in record.meta.migrations do
        listed[name] = true
        if isUnknownMigration(registry, name) then
            return refuse("NewerData", `the record lists the migration "{name}", which this build does not know`)
        end
    end

    local detect = registry.detectYields ~= false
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
                local decoded = callGame(detect, decode, value)
                if not decoded.ok then
                    if decoded.failure.kind == "Yielded" then
                        return refuse("Yielded", `slice "{key}" yielded in its codec: {decoded.failure.traceback}`)
                    end
                    return refuse("Corrupt", `slice "{key}" does not decode: {decoded.failure.traceback}`)
                end
                value = decoded.value
            end
            local migrated, names, problem, yielded = runMigrations(entry, value, listed, detect)
            if problem ~= nil then
                return refuse(if yielded then "Yielded" else "MigrationFailed", problem)
            end
            value = fillFromDefault(migrated, entry.default)
            local checked = callGame(detect, entry.validate, value)
            if not checked.ok then
                local reason: SliceTypes.LoadRefusal = if checked.failure.kind == "Yielded"
                    then "Yielded"
                    else "Corrupt"
                return refuse(
                    reason,
                    `slice "{key}" {string.lower(checked.failure.kind)} in its validator: {checked.failure.traceback}`
                )
            elseif checked.value ~= true then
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
