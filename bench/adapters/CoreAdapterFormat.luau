-- Constants of the adapter of this repository's core (`createPlayerDataAdapter`).
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local buildName = require("../../src/core/naming/buildName")

local GAME = "bench"
local DATA_VERSION = 1

-- The channel of the core's `allow` each transfer of `gameTransfers` goes through, which the
-- switch of that name closes (X1, design 11.6). Typed as a map: it is indexed by any name.
local CHANNELS: { [string]: string } = {
    gift = "gifts",
    depositCoins = "deposits",
    depositItem = "deposits",
    -- A pick-up hands an item from one player to another: a channel of its own.
    pickUp = "drops",
}
table.freeze(CHANNELS)
-- The debits the plug-in `rateLimit` counts on the adapter with its modules (E6): a gift and a
-- chest deposit of coins or of an item, each a gesture that writes at once.
local LIMITED_OPERATIONS: { string } = { "giftDebit", "depositDebit", "takeItem" }
table.freeze(LIMITED_OPERATIONS)

-- What the `unlocked` mode keeps, as requirement C3 states it: complete states saved (E1, E2),
-- the schema (S1 to S6) and its views (A17). Not E5: its checker judges a load by the key at
-- `loaded`, not at the read, which a mode with no lock does not keep; C3 claims it again once a
-- checker judges that.
local UNLOCKED_STATES = { "E1", "E2", "S1", "S2", "S3", "S4", "S5", "S6", "A17" }
table.freeze(UNLOCKED_STATES)

local CoreAdapterFormat = {
    -- The game prefix and the data version of the naming context (design 11.7).
    GAME = GAME,
    DATA_VERSION = DATA_VERSION,
    -- The one slice the test game's data lives in.
    SLICE_KEY = "game",
    -- Where a build that renames the slice keeps it, and the migration that moves it there, a move
    -- from the retired slice (requirement S6, the scenario `sliceRenamedDuringRollout`).
    RENAMED_SLICE_KEY = "progress",
    RENAME_MIGRATION = "renameGame",
    -- The one developer product the adapter hands the receipts module: the grant is the operation
    -- the game names with each receipt, so one product stands for all.
    PRODUCT = 501,
    CHANNELS = CHANNELS,
    LIMITED_OPERATIONS = LIMITED_OPERATIONS,
    -- The kind of dropped item of the test game and the transfer of its pick-up (drops module),
    -- and the store of the decision keys the built-in decision store of the transactions module
    -- names for this game (design 11.4).
    DROP_KIND = "Game.item",
    PICK_UP_TRANSFER = "pickUp",
    DECISION_STORE = buildName(
        { game = GAME, environment = "test", dataVersion = DATA_VERSION },
        TransactionFormat.DECISION_KIND,
        nil,
        false
    ).store,
    -- The shared values of the test game (capability `shared`, design 34): one guild, its bank and
    -- its members, which holds at most `GUILD_MAX_MEMBERS`, and one counter of eggs.
    GUILD_KIND = "guild",
    GUILD_ID = "g1",
    GUILD_MAX_MEMBERS = 6,
    EGGS_KIND = "eggs",
    EGGS_ID = "eggs",
    UNLOCKED_STATES = UNLOCKED_STATES,
    -- One change of the game in this many goes as a mixed `applyAll` (requirement A19, design
    -- 29.4): an update step that copies the data, then the operation on what it left.
    MIXED_STEP_EVERY = 3,
    -- The bounds of the kinds of records the adapter declares in the session mode (N7, N8), and
    -- the keys of their one slice each.
    MAX_SLOTS = 3,
    MAX_MEMBER_RECORDS = 10,
    SLOT_SLICE_KEY = "build",
    MEMBER_SLICE_KEY = "plot",
}

return table.freeze(CoreAdapterFormat)
