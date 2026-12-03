-- The items a record holds ("held", not on the ground nor despawned) in the memory of a server, in
-- id order: a player on the instance of the players, a world on the instance that holds its id
-- (`worldSide`). Empty when the server does not hold the record. What a story picks its next move
-- from, so that its moves name what is there.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local shaped = require("../transfers/shaped")
local worldSide = require("./worldSide")

local BAG: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function itemsHeld(node: TradeTypes.Node, id: KuraTypes.Id): { string }
    if node.server.status() ~= "running" then
        return {}
    end
    local core = if type(id) == "string" then worldSide(node, id) else node.base.core
    local data = core.read(id, "bag")
    local held: { string } = {}
    if data ~= nil then
        for item, state in shaped(BAG, data).items do
            if state == "held" then
                table.insert(held, item)
            end
        end
    end
    table.sort(held)
    return held
end

return itemsHeld
