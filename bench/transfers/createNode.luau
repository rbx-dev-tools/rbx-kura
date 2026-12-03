-- One simulated server with the library and the test game on it: the core, the transfers module,
-- the dropped items, and the slices, operations and transfers of the game.
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createCore = require("./createCore")
local createDrops = require("../../modules/drops/createDrops")
local createInbox = require("../../modules/inbox/createInbox")
local createOrders = require("../../modules/orders/createOrders")
local declareBag = require("./declareBag")
local declareCoins = require("./declareCoins")
local declareMail = require("./declareMail")

local function createNode(
    world: WorldTypes.World,
    name: string,
    options: TransferTypes.NodeOptions?
): TransferTypes.Node
    local server = world.addServer(name)
    local core, store = createCore(server, world)
    local inbox = createInbox(store, options and options.limits)
    local drops = createDrops(
        store,
        inbox,
        { returnSeconds = options and options.returnSeconds, maxItems = options and options.maxItems }
    )
    local orders = createOrders(store, options and options.orders)
    local knowsBonus = options == nil or options.knowsBonus ~= false
    local coins = declareCoins(core, inbox, knowsBonus)
    local bag = declareBag(core, inbox, drops)
    return {
        name = name,
        server = server,
        core = core,
        store = store,
        signals = store.signals,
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
