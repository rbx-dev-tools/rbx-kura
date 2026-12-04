-- An instance of a server beside the players' (`TradeTypes.WorldInstance`): a second
-- `createStore` on the same server, under `storeName`, that holds only string ids. The worlds of
-- a server made with `split` (`TransferFormat.WORLDS_GAME`, a store name of its own, as the
-- two-store way of design 36 has it), the chests and loot tables of one made with `span`, or,
-- with `shareName`, the worlds under the players' store name, so that a record name
-- ("world/ww-1") locates the same key from either instance: the setup in which a transfer of the
-- inbox crosses the two (design 11.3, 36.11).
--
-- The slices, operations and transfers of the test game are declared again: an instance applies
-- only what it declared, by name.
local ServiceTypes = require("../../src/core/services/ServiceTypes")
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
    storeName: string,
    writes: ServiceTypes.WriteWindow?,
    budget: boolean?,
    renewSeconds: number?
): TradeTypes.WorldInstance
    local core, store = createCore(server, world, storeName, writes, budget, renewSeconds)
    local inbox = createInbox(store)
    local drops = createDrops(store, inbox)
    local coins = declareCoins(core, inbox, true)
    local bag = declareBag(core, inbox, drops)
    declareRealm(core)
    return {
        storeName = storeName,
        core = core,
        store = store,
        inbox = inbox,
        gift = coins.gift,
        hand = bag.hand,
        worlds = {},
    }
end

return createWorldInstance
