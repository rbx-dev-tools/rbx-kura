-- Options B and C: the operations of the study written as changes in place, on a deep copy
-- (option B) or on a draft (option C). The two differ only where a function of the `table`
-- library writes: on a draft, `table.insert` and `table.remove` cannot work (see draftOps), so
-- this file is option B's, and draftOps repeats the four operations that need them.
local ImmutTypes = require("../ImmutTypes")

type Inventory = ImmutTypes.Inventory
type Targets = ImmutTypes.Targets

local mutableOps: ImmutTypes.InventoryOps<ImmutTypes.Mutate<Inventory>> = {
    wear = function(data: Inventory, targets: Targets)
        local item = data.items[targets.tool]
        item.durability = (item.durability or 0) - 1
    end,

    addBonus = function(data: Inventory, targets: Targets)
        local bonuses = data.items[targets.equipment].bonuses
        bonuses.luck = (bonuses.luck or 0) + 1
    end,

    addEnchantment = function(data: Inventory, targets: Targets)
        table.insert(data.items[targets.equipment].enchantments, { name = "mending", level = 1 })
    end,

    stack = function(data: Inventory, targets: Targets)
        data.items[targets.stack].count += 5
    end,

    split = function(data: Inventory, targets: Targets)
        local item = data.items[targets.stack]
        item.count -= 1
        local piece = table.clone(item) -- shares nested tables with the stack: frozen right after
        piece.id = `item-{data.nextId}`
        piece.count = 1
        table.insert(data.items, piece)
        data.nextId += 1
    end,

    move = function(data: Inventory, targets: Targets)
        local items = data.items
        items[targets.tool], items[targets.other] = items[targets.other], items[targets.tool]
    end,

    remove = function(data: Inventory, targets: Targets)
        table.remove(data.items, targets.last)
    end,

    add = function(data: Inventory, _targets: Targets)
        table.insert(data.items, {
            id = `item-{data.nextId}`,
            kind = "gear-1",
            count = 1,
            enchantments = { { name = "fire", level = 1 } },
            bonuses = { attack = 3, speed = 0.1 },
            modifiers = {},
            createdAt = 1800000000,
            origin = { source = "shop", place = "zone-1" },
        })
        data.nextId += 1
    end,

    repairAll = function(data: Inventory, _targets: Targets)
        for _, item in data.items do
            local most = item.maxDurability
            if most ~= nil and item.durability ~= most then
                item.durability = most
            end
        end
    end,
}

return mutableOps
