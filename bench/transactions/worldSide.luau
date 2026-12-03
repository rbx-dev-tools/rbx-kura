-- The instance that holds a record of the world `id` on a server, and the worlds it holds by id:
-- on a server made with `span`, the instance of chests or of loot tables whose prefix begins the
-- id; else the second instance of a server made with `split`; else the one instance that holds
-- players and worlds.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransferTypes = require("../transfers/TransferTypes")

local function worldSide(node: TradeTypes.Node, id: string): (TransferTypes.Core, { [string]: KuraTypes.Session })
    for prefix, extra in node.extras do
        if string.sub(id, 1, #prefix) == prefix then
            return extra.core, extra.worlds
        end
    end
    local split = node.split
    if split ~= nil then
        return split.core, split.worlds
    end
    return node.base.core, node.worlds
end

return worldSide
