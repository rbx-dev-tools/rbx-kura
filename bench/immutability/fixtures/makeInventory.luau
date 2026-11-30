-- A deterministic inventory of `size` realistic items (see makeItem), the big slice of the study.
local ImmutTypes = require("../ImmutTypes")
local createPrng = require("../../sim/createPrng")
local makeItem = require("./makeItem")

local function makeInventory(seed: number, size: number): ImmutTypes.Inventory
    local prng = createPrng(seed)
    local items: { ImmutTypes.Item } = {}
    for index = 1, size do
        items[index] = makeItem(prng, index)
    end
    return { items = items, nextId = size + 1 }
end

return makeInventory
