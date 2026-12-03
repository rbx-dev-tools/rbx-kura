-- The ids of every world a server holds, on all its instances: the one of the players, the one of
-- the worlds of a server made with `split`, those of chests and loot tables of one made with `span`.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")

local function heldWorldIds(node: TradeTypes.Node): { string }
    local ids: { string } = {}
    local function add(worlds: { [string]: KuraTypes.Session })
        for id in worlds do
            table.insert(ids, id)
        end
    end
    add(node.worlds)
    local split = node.split
    if split ~= nil then
        add(split.worlds)
    end
    for _, extra in node.extras do
        add(extra.worlds)
    end
    table.sort(ids)
    return ids
end

return heldWorldIds
