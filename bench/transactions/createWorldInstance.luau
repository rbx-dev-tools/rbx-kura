-- The instance of the worlds on a server that keeps players and worlds apart (`TradeTypes.WorldInstance`):
-- a second `createStore` on the same server, with the same store name as the instance of the
-- players, so that both name a world's record "world/ww-<id>" and locate it in the same key. That
-- is what lets a transfer of the inbox leave a player of one instance and land in a world held by
-- the other: the entry is written into the world's key, and the instance that holds the world
-- credits it. A store name of its own for the worlds would send the entry into a key nobody holds.
--
-- The slices, operations and transfers of the test game are declared again: an instance applies
-- only what it declared, by name.
local TradeTypes = require("./TradeTypes")
local WorldTypes = require("../sim/WorldTypes")
local createCore = require("../transfers/createCore")
local createDrops = require("../../modules/drops/createDrops")
local createInbox = require("../../modules/inbox/createInbox")
local declareBag = require("../transfers/declareBag")
local declareCoins = require("../transfers/declareCoins")
local declareRealm = require("../transfers/declareRealm")

local function createWorldInstance(
    server: WorldTypes.Server,
    world: WorldTypes.World,
    budget: boolean?,
    renewSeconds: number?
): TradeTypes.WorldInstance
    local core, store = createCore(server, world, budget, renewSeconds)
    local inbox = createInbox(store)
    local drops = createDrops(store, inbox)
    local coins = declareCoins(core, inbox, true)
    local bag = declareBag(core, inbox, drops)
    declareRealm(core)
    return { core = core, store = store, inbox = inbox, gift = coins.gift, hand = bag.hand, worlds = {} }
end

return createWorldInstance
