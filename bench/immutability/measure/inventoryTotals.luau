-- The totals and uniques a game would declare on the inventory (design 9.1): the materials held,
-- and the ids of the relics, which are unique. A full pass over the 2 000 items, which is what
-- `runOperation` does today, on the old value and on the new one, at every operation.
local ImmutTypes = require("../ImmutTypes")

local function inventoryTotals(data: ImmutTypes.Inventory): (number, { [string]: boolean })
    local materials = 0
    local relics: { [string]: boolean } = {}
    for _, item in data.items do
        if string.sub(item.kind, 1, 9) == "material-" then
            materials += item.count
        elseif string.sub(item.kind, 1, 6) == "relic-" then
            relics[item.id] = true
        end
    end
    return materials, relics
end

return inventoryTotals
