-- Constants of the adapter of this repository's core (`createKuraAdapter`).
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local buildName = require("../../src/core/naming/buildName")

local GAME = "bench"

local CoreAdapterFormat = {
    -- The game prefix and the data version of the naming context (design 11.7).
    GAME = GAME,
    -- The one slice the test game's data lives in.
    SLICE_KEY = "game",
    -- Where a build that renames the slice keeps it, and the migration that moves it there, a move
    -- from the retired slice (requirement S6, the scenario `sliceRenamedDuringRollout`).
    RENAMED_SLICE_KEY = "progress",
    RENAME_MIGRATION = "renameGame",
    -- The one developer product the adapter hands the receipts module: the grant is the operation
    -- the game names with each receipt, so one product stands for all.
    PRODUCT = 501,
    -- The kind of dropped item of the test game and the transfer of its pick-up (drops module),
    -- and the store of the decision keys the built-in decision store of the transactions module
    -- names for this game (design 11.4).
    DROP_KIND = "Game.item",
    PICK_UP_TRANSFER = "pickUp",
    DECISION_STORE = buildName({ storeName = GAME }, TransactionFormat.DECISION_KIND, nil, false).store,
    -- The shared values of the test game (capability `shared`, design 34): one guild, its bank and
    -- its members, which holds at most `GUILD_MAX_MEMBERS`, and one counter of eggs the players add to.
    GUILD_KIND = "guild",
    GUILD_ID = "g1",
    GUILD_MAX_MEMBERS = 6,
    EGGS_KIND = "eggs",
    EGGS_ID = "eggs",
    -- One change of the game in this many goes as a mixed `applyAll` (requirement A19, design
    -- 29.4): an update step that copies the data, then the operation on what it left.
    MIXED_STEP_EVERY = 3,
    -- The world records of the test game (capability `worlds`): the store name of their own
    -- instance, and the one slice of a world.
    WORLD_STORE = "worlds",
    WORLD_SLICE = "world",
}

return table.freeze(CoreAdapterFormat)
