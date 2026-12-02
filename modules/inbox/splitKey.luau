-- The partner record and the sequence number an entry's key names ("player/u1234567890#3",
-- `entryKey`), or nil for a key this build did not write. The number is after the last separator:
-- a record name may hold one, a number never does.
local InboxFormat = require("./InboxFormat")

local function splitKey(key: unknown): (string?, number?)
    if type(key) ~= "string" then
        return nil, nil
    end
    local partner, digits = string.match(key, "^(.+)" .. InboxFormat.KEY_SEPARATOR .. "(%d+)$")
    local seq = if digits ~= nil then tonumber(digits) else nil
    if partner == nil or seq == nil or seq < 1 then
        return nil, nil
    end
    return partner, seq
end

return splitKey
