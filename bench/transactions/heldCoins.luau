-- The balance of a player in the memory of a server, for specs. Zero when the record is not held.
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local shaped = require("../transfers/shaped")

local COINS: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }

local function heldCoins(node: TradeTypes.Node, userId: number): number
    return shaped(COINS, node.base.standin.read(userId, "coins")).balance
end

return heldCoins
