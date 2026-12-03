-- The two operations that move items into and out of a slice of items (`MiningTypes.Items`): a
-- player's bag, a chest of the world, its ground. Pure. `put` refuses an id the slice holds
-- already, `take` an id it does not hold, so a step that would copy or lose an item refuses the
-- whole trade.
local KuraTypes = require("../../src/KuraTypes")
local MiningTypes = require("./MiningTypes")

type Items = MiningTypes.Items

local function declareItemMoves(
    slice: KuraTypes.Slice<Items>,
    prefix: string
): (
    KuraTypes.Operation<Items, string?, Items>,
    KuraTypes.Operation<Items, string?, Items>
)
    local put = slice.operation({
        name = `{prefix}.put`,
        run = function(data, items: Items): (Items?, string?)
            for _, set in { items.blocks, items.tools } do
                for id in set do
                    if data.blocks[id] or data.tools[id] then
                        return nil, "Already"
                    end
                end
            end
            for id in items.blocks do
                data.blocks[id] = true
            end
            for id in items.tools do
                data.tools[id] = true
            end
            return data, nil
        end,
    })
    local take = slice.operation({
        name = `{prefix}.take`,
        run = function(data, items: Items): (Items?, string?)
            for id in items.blocks do
                if not data.blocks[id] then
                    return nil, "NotThere"
                end
                data.blocks[id] = nil
            end
            for id in items.tools do
                if not data.tools[id] then
                    return nil, "NotThere"
                end
                data.tools[id] = nil
            end
            return data, nil
        end,
    })
    return put, take
end

return declareItemMoves
