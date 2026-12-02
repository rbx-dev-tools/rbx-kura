-- Narrows a stored zone to a map of string -> number (the purchase ids of the receipts, the ids of
-- the orders done, each with its order of arrival). Anything that is not such an entry is left
-- out: the zone is read from a key, where nothing is assumed. A new table every time.
local asTable = require("./asTable")

local function readNumbers(zone: unknown): { [string]: number }
    local receipts: { [string]: number } = {}
    local entries = asTable(zone)
    if entries ~= nil then
        for purchaseId, order in entries do
            if type(purchaseId) == "string" and type(order) == "number" then
                receipts[purchaseId] = order
            end
        end
    end
    return receipts
end

return readNumbers
