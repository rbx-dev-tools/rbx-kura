-- The sequence number of a transfer, read from the id of the `Pending` its `send` returned,
-- "<source>><target>#<number>". A number follows the time of the send (design 11.3), so a spec
-- takes it from the transfer instead of counting it.
local TransferTypes = require("./TransferTypes")

local function numberOf(pending: TransferTypes.Pending?): number
    assert(pending ~= nil, "no transfer")
    local digits = string.match(pending.id, "#(%d+)$")
    local number = if digits ~= nil then tonumber(digits) else nil
    assert(number ~= nil, `no number in {pending.id}`)
    return number
end

return numberOf
