-- Picks, once per inventory, the slots the operations act on, so every style changes the same
-- items: the first worn tool, the first item with bonuses, the first stack of two or more.
local ImmutTypes = require("../ImmutTypes")

local function findTargets(inventory: ImmutTypes.Inventory): ImmutTypes.Targets
    local tool, equipment, stack = 0, 0, 0
    for index, item in inventory.items do
        local durability, most = item.durability, item.maxDurability
        if tool == 0 and durability ~= nil and most ~= nil and durability < most and durability > 1 then
            tool = index
        end
        if equipment == 0 and next(item.bonuses) ~= nil then
            equipment = index
        end
        if stack == 0 and item.maxDurability == nil and next(item.bonuses) == nil and item.count >= 2 then
            stack = index
        end
    end
    assert(tool > 0 and equipment > 0 and stack > 0, "the inventory lacks a kind of item")
    local size = #inventory.items
    return { tool = tool, equipment = equipment, stack = stack, other = size - 1, last = math.max(1, size // 2) }
end

return findTargets
