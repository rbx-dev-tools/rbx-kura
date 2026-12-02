-- A stored record as it would be once released (design 35.3): a deep copy with no holder, no lease
-- and no release request, every other field as stored. What `storage = "readOnly"` puts in its
-- memory stores, so a record a live server holds loads at once there, without asking that server
-- for it nor waiting for its lease. A value that is not a record with an owner is copied as it is.
-- Pure.
local asTable = require("../../libraries/asTable")
local deepCopy = require("../../libraries/deepCopy")

local function releasedCopy(value: unknown): unknown
    local copy = deepCopy(value)
    local fields = asTable(copy)
    local meta = if fields ~= nil then asTable(fields.meta) else nil
    local owner = if meta ~= nil then asTable(meta.owner) else nil
    if meta ~= nil and owner ~= nil then
        owner.sessionId = nil
        owner.lease = nil
        meta.release = nil
    end
    return copy
end

return releasedCopy
