-- Runs the declared totals and uniques of a slice on one of its values: the quantities that are
-- value, and the ids of the unique items held (requirements A3, I1).
local SliceTypes = require("./SliceTypes")

local function measureTotals(entry: SliceTypes.Entry, data: unknown): SliceTypes.Measure
    local totals: { [string]: number } = {}
    for name, measure in entry.totals do
        totals[name] = measure(data)
    end
    local uniques: { [string]: boolean } = {}
    local list = entry.uniques
    if list ~= nil then
        for id, held in list(data) do
            if held then
                uniques[id] = true
            end
        end
    end
    return { totals = totals, uniques = uniques }
end

return measureTotals
