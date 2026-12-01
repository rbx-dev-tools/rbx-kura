-- What a session will hold if it takes this record, or why it must not (design 10). Pure: it runs
-- inside write 1, on copies, and on a refusal nothing is written and no lock is taken.
--
-- A record that lists a migration this build does not know, for a slice this build declares, is
-- refused first, as "NewerData" (S3). The stored form of every slice the build reads is then
-- checked before any codec runs (`validateSerialized`, I6): a data store never wrote a form it
-- refuses, so such a slice is "Corrupt". The record migrations run next, on the stored form
-- (S6). Then, for each declared slice in order: decode, run the migrations the record does not
-- list, fill from the default, validate, and check what the next save would write, the value
-- through its codec, as an edit is checked (`isStorable`), because `JSONDecode` keeps bytes that
-- are not UTF-8.
--
-- One failed migration refuses the load with "MigrationFailed" (S2), and so does a slice that a
-- migration of this load produced and that its validator refuses (S5); a slice that does not decode
-- or validate otherwise refuses it with "Corrupt" (I4), as does one whose live value would hold a
-- buffer (checkSlice). A slice is never reset to its default. Slices this build neither declares
-- nor migrates are not looked at, nor are the migrations the record lists for them. A codec, a
-- migration or a validator that yields refuses the load with "Yielded" (A12).
--
-- `kind` is the kind of the record (N7): only the slices that kind holds are read and filled; nil
-- reads every slice, as a tool does.
local NamingTypes = require("../naming/NamingTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local containsBuffer = require("../../libraries/containsBuffer")
local deepCopy = require("../../libraries/deepCopy")
local fillFromDefault = require("./fillFromDefault")
local holdsSlice = require("./holdsSlice")
local isStorable = require("../../libraries/isStorable")
local isUnknownMigration = require("./isUnknownMigration")
local runMigrations = require("./runMigrations")
local runRecordMigrations = require("./runRecordMigrations")
local validateSerialized = require("./validateSerialized")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return { ok = false, reason = reason, detail = detail, data = {}, migrations = {} }
end

-- The keys whose stored form this build reads: the slices it declares and those its record
-- migrations read.
local function readKeys(registry: SliceTypes.Registry, kind: NamingTypes.RecordKind?): { [string]: boolean }
    local keys: { [string]: boolean } = {}
    for key, entry in registry.slices do
        if kind == nil or holdsSlice(entry.kind, kind) then
            keys[key] = true
        end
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
    isStudio: boolean,
    kind: NamingTypes.RecordKind?
): SliceTypes.Prepared
    local listed: { [string]: boolean } = {}
    for _, name in record.meta.migrations do
        listed[name] = true
        if isUnknownMigration(registry, name) then
            return refuse("NewerData", `the record lists the migration "{name}", which this build does not know`)
        end
    end

    local slices: { [string]: unknown } = {}
    for key in readKeys(registry, kind) do
        local stored = record.data[key]
        local problem = validateSerialized(stored)
        if problem ~= nil then
            return refuse("Corrupt", `slice "{key}" holds a stored form a data store refuses: {problem}`)
        end
        slices[key] = deepCopy(stored)
    end

    local detect = registry.detectYields ~= false
    local ran: { string } = {}
    local removed, writtenBy, failed, moveYielded = runRecordMigrations(registry, slices, listed, ran, detect)
    if failed ~= nil then
        return refuse(if moveYielded then "Yielded" else "MigrationFailed", failed)
    end

    local data: { [string]: unknown } = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        if kind ~= nil and not holdsSlice(entry.kind, kind) then
            -- A slice of another kind of record (N7): this record neither holds nor reads it.
            continue
        end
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
                local failure, decoded = callGame(detect, decode, value)
                if failure ~= nil then
                    if failure.kind == "Yielded" then
                        return refuse("Yielded", `slice "{key}" yielded in its codec: {failure.traceback}`)
                    end
                    return refuse("Corrupt", `slice "{key}" does not decode: {failure.traceback}`)
                end
                value = decoded
            end
            local migrated, names, problem, yielded = runMigrations(entry, value, listed, detect)
            if problem ~= nil then
                return refuse(if yielded then "Yielded" else "MigrationFailed", problem)
            end
            value = fillFromDefault(migrated, entry.default)
            local refused, passed = callGame(detect, entry.validate, value)
            if refused ~= nil and refused.kind == "Yielded" then
                return refuse("Yielded", `slice "{key}" yielded in its validator: {refused.traceback}`)
            elseif refused ~= nil or passed ~= true then
                -- The validator of the slice checks the last step of the migrations (S5).
                local last = names[#names] or writtenBy[key]
                local explain = entry.explain
                local mismatch = if refused == nil and explain ~= nil then explain(value) else nil
                local because = if refused ~= nil
                    then `: it raised {refused.traceback}`
                    elseif mismatch ~= nil then ` ({mismatch})`
                    else ""
                if last ~= nil then
                    return refuse(
                        "MigrationFailed",
                        `slice "{key}": its validator refuses what the migration "{last}" produced{because}`
                    )
                elseif refused ~= nil then
                    return refuse("Corrupt", `slice "{key}" raised in its validator{because}`)
                end
                return refuse("Corrupt", `slice "{key}" does not pass its validator{because}`)
            end
            -- What the next save would write: the value through its codec, as an edit is checked.
            local again: unknown = value
            local encode = entry.encode
            if encode ~= nil then
                local encodeFailure, encoded = callGame(detect, encode, value)
                if encodeFailure ~= nil then
                    local encodeYielded = encodeFailure.kind == "Yielded"
                    return refuse(
                        if encodeYielded then "Yielded" else "Corrupt",
                        `slice "{key}" does not encode again once decoded: {encodeFailure.traceback}`
                    )
                end
                again = encoded
            end
            local storable, notStorable = isStorable(again)
            if not storable then
                return refuse(
                    "Corrupt",
                    `slice "{key}" holds, once decoded, {notStorable or "a value a data store refuses"}`
                )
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
    return { ok = true, data = data, migrations = ran, removed = if #removed > 0 then removed else nil }
end

return prepareLoad
