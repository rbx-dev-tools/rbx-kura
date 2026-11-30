-- Whether a player has an item in the memory of a server, for specs.
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local shaped = require("../transfers/shaped")

local BAG: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function heldItem(node: TradeTypes.Node, userId: number, item: string): boolean
    return shaped(BAG, node.base.standin.read(userId, "bag")).items[item] ~= nil
end

return heldItem
