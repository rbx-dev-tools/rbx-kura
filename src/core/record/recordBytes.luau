-- The size of a record as a data store counts it against the limit of a key (requirement E7): the
-- length of its JSON, exactly, without encoding the whole record. `value` is what `writeRecord`
-- returns. The JSON of an object is its fields side by side, so the length of the record is the
-- length of its shell (`format` and `meta`, small, encoded at every save) plus, for each slice,
-- the length of its key and of its stored form. The form of a slice that did not change since it
-- was last measured keeps its length (`form.bytes`), so a save encodes only what changed, once,
-- and a renewal with nothing changed encodes no data at all (E10). A slice the session does not
-- declare, kept as the key held it, is measured each time.
--
-- The lengths come from the encoder of the services (HttpService:JSONEncode), or from the estimate
-- when there is none, which is never under it (`measureBytes`).
local SliceTypes = require("../slices/SliceTypes")
local asTable = require("../../libraries/asTable")
local measureBytes = require("../../libraries/measureBytes")

local DATA_FIELD = #',"data":'

local function recordBytes(
    value: { [string]: unknown },
    forms: { [string]: SliceTypes.StoredForm },
    encodeJson: ((value: unknown) -> string)?
): number
    local total = measureBytes({ format = value.format, meta = value.meta }, encodeJson) + DATA_FIELD
    local data: { [unknown]: unknown } = asTable(value.data) or {}
    local inner, count = 2, 0
    for key, stored in data do
        count += 1
        local form = if type(key) == "string" then forms[key] else nil
        local bytes: number
        if form ~= nil and rawequal(form.stored, stored) then
            bytes = form.bytes or measureBytes(stored, encodeJson)
            form.bytes = bytes
        else
            bytes = measureBytes(stored, encodeJson)
        end
        inner += measureBytes(key, encodeJson) + 1 + bytes
    end
    return total + inner + math.max(count - 1, 0)
end

return recordBytes
