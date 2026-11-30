-- The opening of a spec: a seller (1001) with one item and a buyer (1002) with 100 coins on one
-- server, both saved. Returns the item.
local TradeTypes = require("./TradeTypes")

local SELLER, BUYER = 1001, 1002

local function startPair(stage: TradeTypes.Stage, node: TradeTypes.Node): string
    stage.join(node, SELLER)
    stage.join(node, BUYER)
    assert(stage.joined(node, SELLER, 30) and stage.joined(node, BUYER, 30), "not loaded")
    stage.mint(node, BUYER, 100)
    local item = stage.mintItem(node, SELLER)
    assert(item ~= nil, "no item")
    stage.sleep(11)
    return item
end

return startPair
