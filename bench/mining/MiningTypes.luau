-- Types of the mining scenario (`miningCommit`): a Minecraft-like world whose terrain is Kura
-- records, one per region, beside the records of its players and of the world itself, and the
-- blocks the players mine and place committed with the items they give or take
-- (`docs/guides/recipes.md`, "Terrain as records").
--
-- Every block of the run has a unique id, and mining it gives the item of that id, so the check
-- is exact: an id is in exactly one place at rest, a cell of a region or an item of a record.
local KuraTypes = require("../../src/KuraTypes")
local SimTypes = require("../sim/SimTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")
local WorldTypes = require("../sim/WorldTypes")

-- `ours` commits the block changes and their items in one trade; `naive` applies each to its own
-- record at once, saved by the renewal of its own store: the pattern the scenario must catch.
export type Library = "ours" | "naive"

-- The items of a record: blocks, which can be placed again, and tools crafted from one, which
-- keep the id of their block. A player's bag, a chest of the world, the ground of the world.
export type Items = { blocks: { [string]: boolean }, tools: { [string]: boolean } }

-- The terrain of one region: 4 bytes a cell, the id of its block, 0 for air.
export type Region = { blocks: string }

-- One cell changed in a batch: what the record held when the batch began, and what it holds now.
export type Change = { cell: number, from: number, to: number }

-- What changed in a region since its last commit, held by the server only: no record has it.
export type Batch = {
    changes: { [number]: Change },
    -- Items each player got from a block mined, and items each spent on a block placed.
    gains: { [number]: { [string]: boolean } },
    spends: { [number]: { [string]: boolean } },
}

-- What one use of an item does with it, all on records that hold it already: "take" brings an
-- item of the world's chest or ground back to the player.
export type Use = "craft" | "give" | "chest" | "drop" | "take"

-- The renewal period of each store, in seconds.
export type Renewals = { players: number, worlds: number, regions: number }

-- The handles of one server's three stores: what both libraries play with.
export type Kit = {
    players: KuraTypes.Store,
    worlds: KuraTypes.Store,
    regions: KuraTypes.Store,
    bag: KuraTypes.Slice<Items>,
    chest: KuraTypes.Slice<Items>,
    ground: KuraTypes.Slice<Items>,
    region: KuraTypes.Slice<Region>,
    setBlocks: KuraTypes.Operation<{ Change }, string?, Region>,
    generate: KuraTypes.Operation<string, string?, Region>,
    gain: KuraTypes.Operation<Items, string?, Items>,
    spend: KuraTypes.Operation<Items, string?, Items>,
    craft: KuraTypes.Operation<string, string?, Items>,
    store: KuraTypes.Operation<Items, string?, Items>,
    unstore: KuraTypes.Operation<Items, string?, Items>,
    drop: KuraTypes.Operation<Items, string?, Items>,
    pick: KuraTypes.Operation<Items, string?, Items>,
    transactions: TransactionTypes.Transactions,
    -- Counts of what the game did, for the summary.
    counters: { [string]: number },
}

-- What the scenario asks of the game on one server. `mine` and `place` change the terrain the
-- players see; `use` acts on an item, yields, and says whether it was done.
export type Game = {
    mine: (userId: number, regionId: string, cell: number) -> boolean,
    place: (userId: number, regionId: string, cell: number, item: string) -> boolean,
    use: (userId: number, item: string, use: Use, other: number?) -> boolean,
    -- The block the players see at a cell; nil when the region is not held here.
    blockAt: (regionId: string, cell: number) -> number?,
    -- The items a player sees in their inventory: in the record, or mined and not committed yet.
    inventory: (userId: number) -> { string },
    -- Commits what changed in a region, or every region (`nil`), and waits. Yields.
    commit: (regionId: string?) -> (),
    -- Before a record is released: what the game commits first. Yields.
    beforeRelease: (id: KuraTypes.Id) -> (),
}

-- One simulated server: its three stores, the game on them, and what it holds.
export type Node = {
    name: string,
    server: WorldTypes.Server,
    kit: Kit,
    game: Game,
    library: Library,
    -- The players and regions loaded here, and those on their way.
    players: { [number]: KuraTypes.Session },
    regions: { [string]: KuraTypes.Session },
    -- The records on their way in or out, by name ("u<id>" or the region id).
    loading: { [string]: boolean },
    world: KuraTypes.Session?,
    -- Where each player is: the index of the region they stand in.
    positions: { [number]: number },
}

export type Violation = { id: string, rule: string, detail: string }

-- What the story works with. It runs as the director thread of the world; an action on a server
-- that is not running does nothing.
export type Stage = {
    world: WorldTypes.World,
    random: SimTypes.Prng,
    library: Library,
    nodes: { Node },
    counters: { [string]: number },
    renewals: Renewals,
    node: (name: string) -> Node,
    sleep: (seconds: number) -> (),
    running: (node: Node) -> boolean,
    -- A player joins or leaves (the game commits first, then the record is released).
    join: (node: Node, userId: number) -> (),
    leave: (node: Node, userId: number) -> (),
    -- The world record, loaded with no player and released.
    holdWorld: (node: Node) -> (),
    freeWorld: (node: Node) -> (),
    -- Loads the regions near a player that are not held, releases those nobody is near.
    sync: (node: Node) -> (),
    -- The platform closes the server: BindToClose, then it stops. Does not yield.
    shutdown: (node: Node) -> (),
}

export type RunResult = {
    library: Library,
    seed: number,
    world: WorldTypes.World,
    violations: { Violation },
    rested: boolean,
    renewals: Renewals,
    counters: { [string]: number },
    -- Writes committed by store, during play, and the minutes of play they were counted over.
    writes: { [string]: number },
    playMinutes: number,
    seconds: number,
}

export type Summary = {
    library: Library,
    seeds: number,
    breachedSeeds: number,
    violations: { [string]: number },
    failingSeeds: { [string]: { number } },
    examples: { [string]: string },
    counters: { [string]: number },
    writes: { [string]: number },
    playMinutes: number,
}

-- The random source of a run.
export type Prng = SimTypes.Prng

return nil
