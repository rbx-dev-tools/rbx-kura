-- Constants of the mining scenario (`miningCommit`).
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local buildName = require("../../src/core/naming/buildName")

local PLAYERS, WORLDS, REGIONS = "players", "worlds", "regions"

local function storeOf(storeName: string, kind: string): string
    return buildName({ storeName = storeName }, kind, nil, false).store
end

return table.freeze({
    PLAYERS = PLAYERS,
    WORLDS = WORLDS,
    REGIONS = REGIONS,
    -- The data stores of the records and of the decisions, as `buildName` derives them.
    PLAYER_STORE = storeOf(PLAYERS, "player"),
    WORLD_STORE = storeOf(WORLDS, "world"),
    REGION_STORE = storeOf(REGIONS, "world"),
    DECISION_STORE = storeOf(PLAYERS, TransactionFormat.DECISION_KIND),
    -- The renewal periods of the owner's layout: players 10 s, the world 10 s, regions 30 s. Half
    -- the seeds run it; the others draw each store's period from RENEW_CHOICES, so that the
    -- pattern is proved whatever the period of each store.
    LAYOUT_RENEWALS = { players = 10, worlds = 10, regions = 30 },
    RENEW_CHOICES = { 10, 20, 30 },
    -- One world, its regions "w1-r1" to "w1-r6", each of CELLS cells.
    WORLD = "w1",
    REGION_COUNT = 6,
    CELLS = 24,
    -- A player is near the region they stand in and the next one: at most two loaded for them
    -- (voxel-engine loads four at most; two keeps the run short and the regions changing hands).
    NEAR = 2,
    -- Made-up user ids of the right shape.
    USERS = { 1000000001, 1000000002, 1000000003, 1000000004 },
    -- How often the game commits what changed (ours), and the tick of the players' actions.
    COMMIT_SECONDS = 10,
    TICK_SECONDS = 0.5,
    -- How long the players play on each server, and how many servers take the world in turn.
    PLAY_SECONDS = 120,
    SERVERS = 2,
    -- Waits of a load and of the rest.
    LOAD_SECONDS = 150,
    RELEASE_SECONDS = 40,
    REST_ROUNDS = 3,
    -- The block id of a cell: 1000 per region, so that every block of the run has its own id.
    BLOCKS_PER_REGION = 1000,
})
