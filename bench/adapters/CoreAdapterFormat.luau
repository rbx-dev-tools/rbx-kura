-- Constants of the adapter of this repository's core (`createPlayerDataAdapter`).
local CoreAdapterFormat = {
    -- The game prefix and the data version of the naming context (design 11.7).
    GAME = "bench",
    DATA_VERSION = 1,
    -- The one slice the test game's data lives in.
    SLICE_KEY = "game",
}

return table.freeze(CoreAdapterFormat)
