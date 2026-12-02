-- One simulated server with the library and the test game on it: the core, the transfers module,
-- the dropped items, and the slices, operations and transfers of the game.
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createCore = require("./createCore")
local createDrops = require("../../src/modules/drops/createDrops")
local createInbox = require("../../src/modules/inbox/createInbox")
local createOrders = require("../../src/modules/orders/createOrders")
local declareBag = require("./declareBag")
local declareCoins = require("./declareCoins")
local declareMail = require("./declareMail")

local function createNode(
    world: WorldTypes.World,
    name: string,
    options: TransferTypes.NodeOptions?
): TransferTypes.Node
    local server = world.addServer(name)
    local core, playerData = createCore(server, world)
    local inbox = createInbox(playerData, options and options.limits)
    local drops = createDrops(playerData, inbox, { returnSeconds = options and options.returnSeconds })
    local orders = createOrders(playerData, options and options.orders)
    local knowsBonus = options == nil or options.knowsBonus ~= false
    local coins = declareCoins(core, inbox, knowsBonus)
    local bag = declareBag(core, inbox, drops)
    return {
        name = name,
        server = server,
        core = core,
        signals = playerData.signals,
        inbox = inbox,
        drops = drops,
        orders = orders,
        gift = coins.gift,
        bonus = coins.bonus,
        hand = bag.hand,
        letter = declareMail(core, inbox),
        items = bag.items,
        sessions = {},
    }
end

return createNode
