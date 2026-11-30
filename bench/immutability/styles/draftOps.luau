-- Option C: the operations of the study on a draft. Five are option B's as they are (see
-- mutableOps); the four that call a writing function of the `table` library need the draft's
-- `insert` and `remove`, and `split` cannot `table.clone` a draft (its metatable is locked, so the
-- clone raises): it builds the new stack field by field.
local ImmutTypes = require("../ImmutTypes")
local insert = require("../draft/insert")
local mutableOps = require("./mutableOps")
local remove = require("../draft/remove")

type Inventory = ImmutTypes.Inventory
type Targets = ImmutTypes.Targets

local draftOps: ImmutTypes.InventoryOps<ImmutTypes.Mutate<Inventory>> = {
    wear = mutableOps.wear,
    addBonus = mutableOps.addBonus,
    stack = mutableOps.stack,
    move = mutableOps.move,
    repairAll = mutableOps.repairAll,

    addEnchantment = function(data: Inventory, targets: Targets)
        insert(data.items[targets.equipment].enchantments, { name = "mending", level = 1 })
    end,

    split = function(data: Inventory, targets: Targets)
        local item = data.items[targets.stack]
        item.count -= 1
        insert(data.items, {
            id = `item-{data.nextId}`,
            kind = item.kind,
            count = 1,
            enchantments = item.enchantments,
            bonuses = item.bonuses,
            modifiers = item.modifiers,
            createdAt = item.createdAt,
            origin = item.origin,
        })
        data.nextId += 1
    end,

    remove = function(data: Inventory, targets: Targets)
        remove(data.items, targets.last)
    end,

    add = function(data: Inventory, _targets: Targets)
        insert(data.items, {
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
}

return draftOps
