-- Narrows a stored receipts zone to purchase id -> order of arrival. Anything that is not such an
-- entry is left out: the zone is read from a key, where nothing is assumed.
local asTable = require("../../libraries/asTable")

local function readReceipts(zone: unknown): { [string]: number }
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

return readReceipts
