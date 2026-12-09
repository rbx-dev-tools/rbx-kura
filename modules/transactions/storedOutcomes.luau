-- The outcomes a record keeps, as the zone `tx` stores them (design 38.3): by transaction id, `n`
-- for an applied trade and `-n` for an aborted one, which `readZone` turns back. Pure.
local TransactionTypes = require("./TransactionTypes")

local function storedOutcomes(resolved: { [string]: TransactionTypes.Recorded }): { [string]: number }
    local stored: { [string]: number } = {}
    for id, recorded in resolved do
        stored[id] = if recorded.outcome == "applied" then recorded.n else -recorded.n
    end
    return stored
end

return storedOutcomes
