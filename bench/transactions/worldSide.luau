-- The instance that holds the worlds on a server, and the worlds it holds by id: the second
-- instance of a server made with `split`, otherwise the one instance that holds players and worlds.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransferTypes = require("../transfers/TransferTypes")

local function worldSide(node: TradeTypes.Node): (TransferTypes.Core, { [string]: KuraTypes.Session })
    local split = node.split
    if split ~= nil then
        return split.core, split.worlds
    end
    return node.base.core, node.worlds
end

return worldSide
