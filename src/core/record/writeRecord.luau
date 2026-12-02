-- Turns a Record back into the value a data store keeps: the core's fields of `meta` and every
-- zone, side by side (design 4.1). Zones a build does not know come out as they went in.
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")

local function withoutZeros(numbers: { [string]: number }?): { [string]: number }?
    if numbers == nil then
        return nil
    end
    local kept: { [string]: number } = {}
    for key, number in numbers do
        if number ~= 0 then
            kept[key] = number
        end
    end
    return if next(kept) == nil then nil else kept
end

local function writeRecord(record: RecordTypes.Record): { [string]: unknown }
    local meta: { [string]: unknown } = {}
    for name, zone in record.zones do
        if RecordFormat.CORE_FIELDS[name] == nil then
            meta[name] = zone
        end
    end
    meta.owner = record.meta.owner
    meta.lastSession = record.meta.lastSession
    meta.release = record.meta.release
    -- Omitted at 0: a slice at version 0 is not listed, and an empty map is not written (30.1).
    meta.versions = withoutZeros(record.meta.versions)
    meta.serializers = withoutZeros(record.meta.serializers)
    meta.written = record.meta.written
    meta.erased = record.meta.erased
    return { format = record.format, data = record.data, meta = meta }
end

return writeRecord
