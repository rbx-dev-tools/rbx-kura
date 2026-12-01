-- The materials total of inventoryTotals, kept per item table in a weak cache: an item that is the
-- same table as before is not looked at again. Sound only when values are immutable and untouched
-- items keep their identity (options A and C, and B once sharing is restored); with B-noshare every
-- item is a new table and the cache never hits.
local ImmutTypes = require("../ImmutTypes")

local function createCachedTotals(): (data: ImmutTypes.Inventory) -> number
    local perItem: { [ImmutTypes.Item]: number } = setmetatable({}, { __mode = "k" }) :: any -- a weak map
    local perList: { [{ ImmutTypes.Item }]: number } = setmetatable({}, { __mode = "k" }) :: any
    return function(data: ImmutTypes.Inventory): number
        local known = perList[data.items]
        if known ~= nil then
            return known
        end
        local materials = 0
        for _, item in data.items do
            local amount = perItem[item]
            if amount == nil then
                amount = if string.sub(item.kind, 1, 9) == "material-" then item.count else 0
                perItem[item] = amount
            end
            materials += amount
        end
        perList[data.items] = materials
        return materials
    end
end

return createCachedTotals
