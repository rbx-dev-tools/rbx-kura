-- Narrows a stored value of unknown shape to a Record, or says why it is not one: "Corrupt" for
-- a value that is not a record, "NewerData" for a record of a format this build does not know.
-- Nothing here assumes the value was written by this library.
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")
local asTable = require("../../libraries/asTable")

local function readOwner(value: unknown): RecordTypes.Owner?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local sessionId, epoch, renewCount = fields.sessionId, fields.epoch, fields.renewCount
    if type(epoch) ~= "number" or type(renewCount) ~= "number" then
        return nil
    end
    if sessionId ~= nil and type(sessionId) ~= "string" then
        return nil
    end
    local holder: string? = if type(sessionId) == "string" then sessionId else nil
    return { sessionId = holder, epoch = epoch, renewCount = renewCount }
end

local function readLastSession(value: unknown): RecordTypes.LastSession?
    local fields = asTable(value)
    if fields ~= nil then
        local session, revision = fields.session, fields.revision
        if type(session) == "string" and type(revision) == "number" then
            return { session = session, revision = revision }
        end
    end
    return nil
end

local function readRelease(value: unknown): RecordTypes.ReleaseRequest?
    local fields = asTable(value)
    if fields ~= nil then
        local target, targetEpoch, by = fields.target, fields.targetEpoch, fields.by
        if type(target) == "string" and type(targetEpoch) == "number" and type(by) == "string" then
            return { target = target, targetEpoch = targetEpoch, by = by }
        end
    end
    return nil
end

local function readWritten(value: unknown): RecordTypes.Written?
    local fields = asTable(value)
    if fields ~= nil then
        local build, server, place, at = fields.build, fields.server, fields.place, fields.at
        if
            type(build) == "string"
            and type(server) == "string"
            and type(place) == "number"
            and type(at) == "number"
        then
            return { build = build, server = server, place = place, at = at }
        end
    end
    return nil
end

local function readRecord(value: unknown): (RecordTypes.Record?, RecordTypes.Problem?)
    local fields = asTable(value)
    if fields == nil then
        return nil, "Corrupt"
    end
    local format = fields.format
    if type(format) ~= "number" then
        return nil, "Corrupt"
    elseif format > RecordFormat.FORMAT then
        return nil, "NewerData"
    elseif format ~= RecordFormat.FORMAT then
        return nil, "Corrupt"
    end
    local storedData, storedMeta = asTable(fields.data), asTable(fields.meta)
    if storedData == nil or storedMeta == nil then
        return nil, "Corrupt"
    end
    local owner = readOwner(storedMeta.owner)
    if owner == nil then
        return nil, "Corrupt"
    end

    local data: { [string]: unknown } = {}
    for key, slice in storedData do
        if type(key) ~= "string" then
            return nil, "Corrupt"
        end
        data[key] = slice
    end
    local migrations: { string } = {}
    local listed: { [unknown]: unknown } = asTable(storedMeta.migrations) or {}
    for _, name in listed do
        if type(name) ~= "string" then
            return nil, "Corrupt"
        end
        table.insert(migrations, name)
    end
    local zones: { [string]: unknown } = {}
    for name, zone in storedMeta do
        if type(name) == "string" and RecordFormat.CORE_FIELDS[name] == nil then
            zones[name] = zone
        end
    end
    local erased = storedMeta.erased
    return {
        format = format,
        data = data,
        meta = {
            owner = owner,
            lastSession = readLastSession(storedMeta.lastSession),
            release = readRelease(storedMeta.release),
            migrations = migrations,
            written = readWritten(storedMeta.written),
            erased = if type(erased) == "number" then erased else nil,
        },
        zones = zones,
    },
        nil
end

return readRecord
