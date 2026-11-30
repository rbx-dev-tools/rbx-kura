-- Constants of the adapter of this repository's core (`createPlayerDataAdapter`).

-- The channel of the core's `allow` each transfer of `gameTransfers` goes through, which the
-- switch of that name closes (X1, design 11.6). Typed as a map: it is indexed by any name.
local CHANNELS: { [string]: string } = {
    gift = "gifts",
    depositCoins = "deposits",
    depositItem = "deposits",
}
table.freeze(CHANNELS)

-- What the `unlocked` mode keeps, as requirement C3 states it: complete states saved (E1, E2),
-- nothing written over data a server could not read (E5), and the schema (S1 to S6).
local UNLOCKED_STATES = { "E1", "E2", "E5", "S1", "S2", "S3", "S4", "S5", "S6" }
table.freeze(UNLOCKED_STATES)

local CoreAdapterFormat = {
    -- The game prefix and the data version of the naming context (design 11.7).
    GAME = "bench",
    DATA_VERSION = 1,
    -- The one slice the test game's data lives in.
    SLICE_KEY = "game",
    -- The one developer product the adapter hands the receipts module: the grant is the operation
    -- the game names with each receipt, so one product stands for all.
    PRODUCT = 501,
    CHANNELS = CHANNELS,
    UNLOCKED_STATES = UNLOCKED_STATES,
}

return table.freeze(CoreAdapterFormat)
