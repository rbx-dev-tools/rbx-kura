-- The coins a player has on a server that holds the player's record, as its core reads them.
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local shaped = require("./shaped")

local function readBalance(node: TransferTypes.Node, userId: number): number
    return shaped(TransferFormat.COINS_SAMPLE, node.core.read(userId, "coins")).balance
end

return readBalance
