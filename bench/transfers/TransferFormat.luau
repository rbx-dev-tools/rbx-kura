-- Constants of the transfer scenarios: the game the servers are made for, and the stores its
-- records live in, as the naming function of the core names them.
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local TransferGameTypes = require("./TransferGameTypes")
local buildName = require("../../src/core/naming/buildName")

local GAME = "bench"
local DATA_VERSION = 1
local CONTEXT: NamingTypes.Context = { game = GAME, environment = "test", dataVersion = DATA_VERSION }
-- An empty purse: what `shaped` reads the coins slice as. Only its type matters.
local COINS_SAMPLE: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }

return table.freeze({
    GAME = GAME,
    DATA_VERSION = DATA_VERSION,
    PLAYER_STORE = buildName(CONTEXT, NamingFormat.PLAYER_KIND, nil, false).store,
    WORLD_STORE = buildName(CONTEXT, NamingFormat.WORLD_KIND, nil, false).store,
    -- A load that took this long found a holder and waited for it: counted for the summaries.
    LOAD_WAITED_SECONDS = 5,
    COINS_SAMPLE = COINS_SAMPLE,
})
