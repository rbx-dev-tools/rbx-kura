-- One simulated server with the library and the test game on it: a host, the transfers module,
-- the dropped items, and the slices, operations and transfers of the game.
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createDrops = require("../../src/modules/drops/createDrops")
local createInbox = require("../../src/modules/inbox/createInbox")
local createStandin = require("../standin/createStandin")
local declareBag = require("./declareBag")
local declareCoins = require("./declareCoins")
local declareMail = require("./declareMail")

local function createNode(
    world: WorldTypes.World,
    name: string,
    options: TransferTypes.NodeOptions?
): TransferTypes.Node
    local server = world.addServer(name)
    local standin = createStandin(server, world)
    local inbox = createInbox(standin.host, options and options.limits)
    local drops = createDrops(standin.host, inbox, { returnSeconds = options and options.returnSeconds })
    local knowsBonus = options == nil or options.knowsBonus ~= false
    local coins = declareCoins(standin, inbox, knowsBonus)
    local bag = declareBag(standin, inbox, drops)
    return {
        name = name,
        server = server,
        standin = standin,
        inbox = inbox,
        drops = drops,
        gift = coins.gift,
        bonus = coins.bonus,
        hand = bag.hand,
        letter = declareMail(standin, inbox),
        items = bag.items,
        sessions = {},
    }
end

return createNode
