-- Constants of the transfer scenarios: the game the servers are made for, and the stores its
-- records live in, as the naming function of the core names them.
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local TransferGameTypes = require("./TransferGameTypes")
local buildName = require("../../src/core/naming/buildName")

local GAME = "bench"
local CONTEXT: NamingTypes.Context = { storeName = GAME }
-- An empty purse: what `shaped` reads the coins slice as. Only its type matters.
local COINS_SAMPLE: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }

-- The instances a server of the transaction scenarios may add beside the players' (design 36):
-- the worlds of a server made with `split`, and the chests and loot tables of one made with
-- `span`, each with a store name of its own. An extra instance holds the string ids that begin
-- with its prefix; the worlds instance holds every other string id.
local WORLDS_GAME = "benchworlds"
local EXTRA_INSTANCES = table.freeze({
    table.freeze({ storeName = "benchchests", idPrefix = "box" }),
    table.freeze({ storeName = "benchloot", idPrefix = "loot" }),
})

-- The stores of the records, with the prefix of their record names ("player/u1001",
-- "world/ww1001-1"): players and worlds of one game, which the checkers read alike, then the
-- world stores of the other instances. Every id names one record in one store only, so a record
-- name stays unique across them all.
local function recordStores()
    local world = NamingFormat.WORLD_KIND .. NamingFormat.RECORD_SEPARATOR
    local stores = {
        table.freeze({
            store = buildName(CONTEXT, NamingFormat.PLAYER_KIND, nil, false).store,
            prefix = NamingFormat.PLAYER_KIND .. NamingFormat.RECORD_SEPARATOR,
        }),
        table.freeze({ store = buildName(CONTEXT, NamingFormat.WORLD_KIND, nil, false).store, prefix = world }),
        table.freeze({
            store = buildName({ storeName = WORLDS_GAME }, NamingFormat.WORLD_KIND, nil, false).store,
            prefix = world,
        }),
    }
    for _, extra in EXTRA_INSTANCES do
        table.insert(
            stores,
            table.freeze({
                store = buildName({ storeName = extra.storeName }, NamingFormat.WORLD_KIND, nil, false).store,
                prefix = world,
            })
        )
    end
    return table.freeze(stores)
end

return table.freeze({
    GAME = GAME,
    PLAYER_STORE = buildName(CONTEXT, NamingFormat.PLAYER_KIND, nil, false).store,
    WORLD_STORE = buildName(CONTEXT, NamingFormat.WORLD_KIND, nil, false).store,
    WORLDS_GAME = WORLDS_GAME,
    EXTRA_INSTANCES = EXTRA_INSTANCES,
    RECORD_STORES = recordStores(),
    -- A load that took this long found a holder and waited for it: counted for the summaries.
    LOAD_WAITED_SECONDS = 5,
    COINS_SAMPLE = COINS_SAMPLE,
})
