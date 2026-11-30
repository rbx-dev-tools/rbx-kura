-- Turns a Record back into the value a data store keeps: the core's fields of `meta` and every
-- zone, side by side (design 4.1). Zones a build does not know come out as they went in.
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")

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
    meta.migrations = record.meta.migrations
    meta.written = record.meta.written
    meta.erased = record.meta.erased
    return { format = record.format, data = record.data, meta = meta }
end

return writeRecord
