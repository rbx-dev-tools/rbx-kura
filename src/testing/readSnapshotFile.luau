-- One snapshot file of a slice, read and narrowed (design 30.8): nil when it does not exist, or
-- nil and what is wrong with it when it is not a snapshot file of that slice. `path` names it in
-- every message.
local TestingTypes = require("./TestingTypes")
local asTable = require("../libraries/asTable")
local safeCall = require("../libraries/safeCall")

local function isCount(value: unknown): boolean
    return type(value) == "number" and value >= 0 and value % 1 == 0
end

local function readSnapshotFile(
    files: TestingTypes.SnapshotFiles,
    json: TestingTypes.Json,
    path: string,
    key: string
): (TestingTypes.SnapshotFile?, string?)
    local text = files.read(path)
    if text == nil then
        return nil, nil
    end
    local failure, decoded = safeCall(json.decode, text)
    local fields = asTable(decoded)
    if failure ~= nil or fields == nil then
        return nil, `{path} is not a JSON object{if failure ~= nil then `: {failure.message}` else ""}`
    end
    local serializer, version, stored = fields.serializer, fields.version, asTable(fields.stored)
    if fields.slice ~= key then
        return nil, `{path} is the file of slice {tostring(fields.slice)}, not of {key}`
    elseif not isCount(serializer) or (version ~= nil and not isCount(version)) or stored == nil then
        return nil, `{path} lacks a whole "serializer", a whole "version" or a "stored" list`
    end
    local others: { [string]: TestingTypes.OtherNumbers } = {}
    local listed: { [unknown]: unknown } = asTable(fields.others) or {}
    for name, numbers in listed do
        local pair = asTable(numbers)
        if type(name) ~= "string" or pair == nil or not isCount(pair.version) or not isCount(pair.serializer) then
            return nil, `{path}: "others" holds {tostring(name)} without a whole version and serializer`
        end
        -- Both are whole numbers, checked above.
        others[name] = { version = pair.version :: number, serializer = pair.serializer :: number }
    end
    local samples: { unknown } = {}
    for position = 1, #stored do
        samples[position] = stored[position]
    end
    return {
        name = path,
        slice = key,
        serializer = serializer :: number, -- checked above
        version = if version ~= nil then version :: number else nil, -- checked above
        others = others,
        stored = samples,
    },
        nil
end

return readSnapshotFile
