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

return table.freeze({
    GAME = GAME,
    PLAYER_STORE = buildName(CONTEXT, NamingFormat.PLAYER_KIND, nil, false).store,
    WORLD_STORE = buildName(CONTEXT, NamingFormat.WORLD_KIND, nil, false).store,
    -- The stores of the records, with the prefix of their record names ("player/u1001",
    -- "world/ww1001-1"): players and worlds of one game, which the checkers read alike.
    RECORD_STORES = table.freeze({
        table.freeze({
            store = buildName(CONTEXT, NamingFormat.PLAYER_KIND, nil, false).store,
            prefix = NamingFormat.PLAYER_KIND .. NamingFormat.RECORD_SEPARATOR,
        }),
        table.freeze({
            store = buildName(CONTEXT, NamingFormat.WORLD_KIND, nil, false).store,
            prefix = NamingFormat.WORLD_KIND .. NamingFormat.RECORD_SEPARATOR,
        }),
    }),
    -- A load that took this long found a holder and waited for it: counted for the summaries.
    LOAD_WAITED_SECONDS = 5,
    COINS_SAMPLE = COINS_SAMPLE,
})
