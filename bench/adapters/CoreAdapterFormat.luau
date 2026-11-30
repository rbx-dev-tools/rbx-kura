-- Constants of the adapter of this repository's core (`createPlayerDataAdapter`).

-- The channel of the core's `allow` each transfer of `gameTransfers` goes through, which the
-- switch of that name closes (X1, design 11.6). Typed as a map: it is indexed by any name.
local CHANNELS: { [string]: string } = {
    gift = "gifts",
    depositCoins = "deposits",
    depositItem = "deposits",
}
table.freeze(CHANNELS)

local CoreAdapterFormat = {
    -- The game prefix and the data version of the naming context (design 11.7).
    GAME = "bench",
    DATA_VERSION = 1,
    -- The one slice the test game's data lives in.
    SLICE_KEY = "game",
    -- Where a build that renames the slice keeps it, and the record migration that moves it there
    -- (requirement S6, the scenario `sliceRenamedDuringRollout`).
    RENAMED_SLICE_KEY = "progress",
    RENAME_MIGRATION = "renameGame",
    -- The one developer product the adapter hands the receipts module: the grant is the operation
    -- the game names with each receipt, so one product stands for all.
    PRODUCT = 501,
    CHANNELS = CHANNELS,
}

return table.freeze(CoreAdapterFormat)
