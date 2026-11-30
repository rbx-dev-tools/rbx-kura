-- Option A: the operations of the study written by hand, with `table.clone` along the path they
-- change. Untouched tables are shared with the old value by construction; a forgotten clone
-- writes into a frozen table and raises. One file per style rather than one per operation, on
-- purpose: the study compares the styles side by side (docs/immutability.md).
local ImmutTypes = require("../ImmutTypes")

type Inventory = ImmutTypes.Inventory
type Targets = ImmutTypes.Targets

local manualOps: ImmutTypes.InventoryOps<ImmutTypes.Run<Inventory>> = {
    wear = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        local item = table.clone(items[targets.tool])
        item.durability = (item.durability or 0) - 1
        items[targets.tool] = item
        local new = table.clone(data)
        new.items = items
        return new
    end,

    addBonus = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        local item = table.clone(items[targets.equipment])
        local bonuses = table.clone(item.bonuses)
        bonuses.luck = (bonuses.luck or 0) + 1
        item.bonuses = bonuses
        items[targets.equipment] = item
        local new = table.clone(data)
        new.items = items
        return new
    end,

    addEnchantment = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        local item = table.clone(items[targets.equipment])
        local enchantments = table.clone(item.enchantments)
        table.insert(enchantments, { name = "mending", level = 1 })
        item.enchantments = enchantments
        items[targets.equipment] = item
        local new = table.clone(data)
        new.items = items
        return new
    end,

    stack = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        local item = table.clone(items[targets.stack])
        item.count += 5
        items[targets.stack] = item
        local new = table.clone(data)
        new.items = items
        return new
    end,

    split = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        local item = table.clone(items[targets.stack])
        item.count -= 1
        items[targets.stack] = item
        local piece = table.clone(item) -- shares the frozen nested tables of the stack, harmless
        piece.id = `item-{data.nextId}`
        piece.count = 1
        table.insert(items, piece)
        local new = table.clone(data)
        new.items = items
        new.nextId += 1
        return new
    end,

    move = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        items[targets.tool], items[targets.other] = items[targets.other], items[targets.tool]
        local new = table.clone(data)
        new.items = items
        return new
    end,

    remove = function(data: Inventory, targets: Targets): Inventory
        local items = table.clone(data.items)
        table.remove(items, targets.last)
        local new = table.clone(data)
        new.items = items
        return new
    end,

    add = function(data: Inventory, _targets: Targets): Inventory
        local items = table.clone(data.items)
        table.insert(items, {
            id = `item-{data.nextId}`,
            kind = "gear-1",
            count = 1,
            enchantments = { { name = "fire", level = 1 } },
            bonuses = { attack = 3, speed = 0.1 },
            modifiers = {},
            createdAt = 1800000000,
            origin = { source = "shop", place = "zone-1" },
        })
        local new = table.clone(data)
        new.items = items
        new.nextId += 1
        return new
    end,

    repairAll = function(data: Inventory, _targets: Targets): Inventory
        local items: { ImmutTypes.Item }? = nil
        for index, item in data.items do
            local most = item.maxDurability
            if most ~= nil and item.durability ~= most then
                local changed = items or table.clone(data.items)
                items = changed
                local repaired = table.clone(item)
                repaired.durability = most
                changed[index] = repaired
            end
        end
        if items == nil then
            return data
        end
        local new = table.clone(data)
        new.items = items
        return new
    end,
}

return manualOps
