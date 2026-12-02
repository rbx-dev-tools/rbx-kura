-- The stored form of an entry (design 11.3): what its key and its zone do not already say. The
-- partner and the number are in the key, the record that holds the zone is the other end, and
-- empty amounts are left out (requirement C1: no field without a use).
local InboxTypes = require("./InboxTypes")

local function storedDelivery(entry: InboxTypes.Delivery): InboxTypes.StoredDelivery
    return {
        after = entry.after,
        operation = entry.operation,
        args = entry.args,
        amounts = if next(entry.amounts) ~= nil then entry.amounts else nil,
        uniques = entry.uniques,
    }
end

return storedDelivery
