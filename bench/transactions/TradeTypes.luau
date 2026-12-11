-- Types of the transaction scenarios: the stories the transactions module is run through, one
-- seed at a time, and what is checked on the records they leave.
--
-- A scenario only sees a `Stage`. The servers run on the core of the library (the node of the
-- transfer scenarios), with the transfers module beside the transactions. Each scenario runs with
-- one of two libraries: `ours`, the module of `modules/transactions`, and `naive`, a
-- transaction made of one write per record with no decision, which every scenario must catch.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local InboxTypes = require("../../modules/inbox/InboxTypes")
local KuraTypes = require("../../src/KuraTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local ShopTypes = require("./ShopTypes")
local SimTypes = require("../sim/SimTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")
local TransferTypes = require("../transfers/TransferTypes")
local WorldTypes = require("../sim/WorldTypes")

export type Library = "ours" | "naive"

export type Pending = KuraTypes.Pending<nil>

-- What a spec changes about one server: a rule of the game (`allow`), a plug-in beside the module
-- that blocks the moves of value (`moveBlocked`), the members of the host the module is given
-- (`host` replaces them in place), and the limits of the module.
export type NodeOptions = {
    allow: KuraTypes.AllowHook?,
    moveBlocked: ((session: KuraTypes.Session, slice: string?) -> KuraTypes.BlockReason?)?,
    host: ((host: KuraTypes.Host) -> ())?,
    maxParticipants: number?,
    abortSeconds: number?,
    -- True for a server that holds its worlds in a second instance (`WorldInstance`), with a store
    -- name of its own, as a game with a store of players and a store of worlds does: the
    -- transactions module is created over both (design 36).
    split: boolean?,
    -- True for a server that also holds chests and loot tables in instances of their own
    -- (`TransferFormat.EXTRA_INSTANCES`), all in the module's group: four stores. Implies `split`.
    span: boolean?,
    -- True for the second instance of `split` to keep the players' store name and stay out of the
    -- group: the setup in which the inbox crosses two instances (design 11.3, 36.11).
    shareName: boolean?,
    -- True for a server whose instances read its request budget (`TransferTypes.NodeOptions`).
    budget: boolean?,
    -- True for a server that sells a product acting on a world (`worldPurchase`): the receipts
    -- module on the players' instance, vouchers there and boosts on the worlds (`ShopTypes`).
    shop: boolean?,
    -- The renewal period of its instances (option `renewSeconds`), the default when nil.
    renewSeconds: number?,
}

-- An instance of a server beside the players': the worlds of a server made with `split`, or the
-- chests or loot tables of one made with `span`. The slices, operations and transfers of the test
-- game are declared again: an instance applies only what it declared, by name. It holds only
-- string ids.
export type WorldInstance = {
    storeName: string,
    core: TransferTypes.Core,
    store: KuraTypes.Store,
    inbox: InboxTypes.Inbox,
    gift: InboxTypes.Transfer,
    hand: InboxTypes.Transfer,
    -- The worlds it holds, by id.
    worlds: { [string]: KuraTypes.Session },
}

-- One simulated server: the node of the transfer scenarios (core, inbox, test game), with a
-- transaction on top.
export type Node = {
    name: string,
    server: WorldTypes.Server,
    base: TransferTypes.Node,
    library: Library,
    -- What the server was made with: the instances it has.
    options: NodeOptions,
    -- The module and its state, for specs. Nil on a naive node.
    transactions: TransactionTypes.Transactions?,
    state: TransactionTypes.State?,
    transact: (steps: { KuraTypes.OperationStep }) -> Pending,
    -- The sweep of orphan transactions, through short sessions on this server. Yields.
    sweep: (ids: { string }) -> TransactionTypes.SweepReport,
    -- The plug-in the module registered, for a spec that calls a hook itself. Nil on a naive node.
    plugin: KuraTypes.Plugin?,
    -- The worlds the instance of the players holds too, by id (one store for both).
    worlds: { [string]: KuraTypes.Session },
    -- The instance of the worlds, on a server made with `split`.
    split: WorldInstance?,
    -- The instances of chests and loot tables, on a server made with `span`, by id prefix.
    extras: { [string]: WorldInstance },
    -- The receipts module of a server made with `shop`.
    receipts: ReceiptTypes.Receipts?,
}

-- One trade a story started: an item against coins, or a move of an item and coins between a
-- player and a world (`move`), all or nothing either way. The coins leg carries the id of the
-- trade on both sides, which is what tells, from the keys, whether it was applied.
export type Trade = {
    -- The id of the coins leg, unique in the run.
    id: string,
    -- Who gives the item and who gets it.
    seller: KuraTypes.Id,
    buyer: KuraTypes.Id,
    item: string?,
    price: number,
    -- Who pays the coins and who gets them: the buyer and the seller in a trade, the giver and
    -- the receiver of the item in a move.
    payer: KuraTypes.Id,
    payee: KuraTypes.Id,
    pending: Pending,
}

-- One world a story asked to create for a player.
export type Creation = {
    world: string,
    owner: number,
    -- The transaction that creates it, on a server that holds players and worlds in one store; nil
    -- when the creation is the pattern of two instances, or never started.
    pending: Pending?,
}

-- One item of a bundle and where it goes.
export type ItemLeg = { from: KuraTypes.Id, to: KuraTypes.Id, item: string }

export type Violation = { id: string, rule: string, detail: string }

-- What a scenario script works with. It runs as the director thread of the world. Every action
-- is refused, with nil or false, when its server is not running.
export type Stage = {
    world: WorldTypes.World,
    random: SimTypes.Prng,
    library: Library,
    nodes: { Node },
    trades: { Trade },
    creations: { Creation },
    -- The purchases and the redemptions of a story that sells a product acting on a world.
    shop: ShopTypes.Shop,
    -- The instances of the stage's servers, from the first server made: what the rest phase
    -- makes its servers with (`split`, `span`, `shareName`, `shop` only).
    layout: NodeOptions,
    -- What a story itself found wrong.
    violations: { Violation },
    node: (name: string, options: NodeOptions?) -> Node,
    sleep: (seconds: number) -> (),
    join: (node: Node, userId: number) -> (),
    joined: (node: Node, userId: number, timeout: number) -> boolean,
    leave: (node: Node, userId: number) -> (),
    mint: (node: Node, userId: number, amount: number) -> boolean,
    mintItem: (node: Node, userId: number) -> string?,
    gift: (node: Node, from: number, to: number, amount: number) -> boolean,
    -- `seller` hands `item` to `buyer` against `price` coins, all or nothing.
    trade: (node: Node, seller: number, buyer: number, item: string, price: number) -> Trade?,
    -- Starts the load of a world on a server, by the instance that holds the worlds there, with no
    -- player; `held` waits for it, `free` saves and releases it.
    hold: (node: Node, worldId: string) -> (),
    held: (node: Node, worldId: string, timeout: number) -> boolean,
    free: (node: Node, worldId: string) -> (),
    -- `from` gives `item` (when set) and `amount` coins to `to`, all or nothing, through the
    -- transactions module: a player and a world of one instance.
    move: (node: Node, from: KuraTypes.Id, to: KuraTypes.Id, item: string?, amount: number) -> Trade?,
    -- Several items in one transaction, each leg from its giver to its receiver, with `amount` coins
    -- from `payer` to `payee` (the leg the checks read the trade by): a death drop, a batched
    -- session at a chest, a trade over three or four stores.
    bundle: (node: Node, legs: { ItemLeg }, payer: KuraTypes.Id, payee: KuraTypes.Id, amount: number) -> Trade?,
    -- Destroys an item that lies in a world, by a declared operation of the world (a despawn after
    -- a timer): it stays in the record, marked "despawned", never silently gone. False if refused.
    despawn: (node: Node, worldId: string, item: string) -> boolean,
    -- The same through the inbox (T3), from the instance that holds `from` to the record `to`,
    -- which may be held by the other instance of the server. Nil when refused at once.
    send: (node: Node, from: KuraTypes.Id, to: KuraTypes.Id, item: string?, amount: number) -> boolean,
    -- Creates a world for a player, by the pattern of the server (`docs/transactions.md`, "A
    -- world and its index"): one transaction on one instance, or the intent first on two. Starts
    -- a thread of the server and returns the id of the world.
    create: (node: Node, userId: number) -> string?,
    -- Finishes the worlds a player's index lists as being created: what a game runs when the
    -- player's record is loaded. Starts a thread of the server; `resumed` says when it ended.
    resume: (node: Node, userId: number) -> () -> boolean,
    -- The platform closes the server: its BindToClose runs, then it stops. Does not yield.
    shutdown: (node: Node) -> (),
    -- Calls `observer` at each committed write of a server, after `skip` of them. Returns its stop.
    watchWrites: (server: string, observer: (count: number, store: string, key: string) -> ()) -> () -> (),
    expect: (holds: boolean, id: string, rule: string, detail: string) -> (),
}

export type Scenario = {
    name: string,
    -- One line for the tables of the documentation.
    summary: string,
    -- Requirement ids the scenario is there for.
    proves: { string },
    -- The broken variants of spec/broken whose counter-example the story plays.
    patterns: { string },
    run: (stage: Stage) -> (),
}

-- The troubles of the body of a trade soup (`runTradeSoup`): how many servers freeze and crash at
-- most, and the kind of fault a step that injects one injects, drawn by `pickFault` (nil: none).
-- The rule it starts hits UpdateAsync on one store and one server, for a few calls.
export type TradeSoupPlan = {
    freezes: number,
    crashes: number,
    pickFault: (random: SimTypes.Prng) -> DataStoreTypes.FaultRule?,
}

-- What one record a server holds held at one moment against its key (`markRecords`): what a
-- shutdown that cannot write it would lose.
export type RecordMark = {
    -- Its coins, its bag or its zone of transactions differ from its key.
    value: boolean,
    -- Its progress (the `next` counter of its realm slice) differs from its key.
    progress: boolean,
    -- That counter in memory, and in its key.
    next: number,
    storedNext: number,
}

-- A write that changed the owned data of a record and did not come from its owner.
export type OwnerBreach = { t: number, key: string, detail: string }

export type RunResult = {
    scenario: string,
    library: Library,
    seed: number,
    world: WorldTypes.World,
    trades: { Trade },
    creations: { Creation },
    shop: ShopTypes.Shop,
    -- What `outcome` of the module answered for each trade at the end, by trade id.
    late: { [string]: string },
    violations: { Violation },
    ownerBreaches: { OwnerBreach },
    -- False when the records were not all resolved and released within the time given to rest.
    rested: boolean,
    counters: { [string]: number },
    seconds: number,
    steps: number,
}

-- One stored record, as the checker reads it.
export type Stored = {
    name: string,
    record: RecordTypes.Record,
    zone: TransactionTypes.Memory,
}

export type Report = {
    violations: { Violation },
    -- Counts of the run, for the summary of a sweep.
    trades: number,
    done: number,
    failed: number,
    unresolved: number,
    -- Trades whose result never settled: the server that coordinated them stopped.
    silent: number,
    refused: { [string]: number },
    counters: { [string]: number },
}

-- What a sweep of one scenario with one library found over its seeds.
export type Summary = {
    scenario: string,
    library: Library,
    seeds: number,
    -- Violations over all seeds, by requirement id, and the seeds in which each id was breached.
    violations: { [string]: number },
    failingSeeds: { [string]: { number } },
    -- Seeds with at least one violation.
    breachedSeeds: number,
    -- One example of each breached rule, with the seed to replay.
    examples: { [string]: string },
    trades: number,
    done: number,
    failed: number,
    unresolved: number,
    -- Trades whose result never settled: the server that coordinated them stopped.
    silent: number,
    refused: { [string]: number },
    counters: { [string]: number },
    virtualSeconds: number,
    steps: number,
}

-- One change of one place of a file of `modules/transactions` that a spec must catch. `old`
-- is plain text found exactly once in the file; `model` names the broken variant of spec/broken
-- the mutant is the Luau form of.
export type Mutant = { file: string, old: string, new: string, model: string? }

-- What the sweep of orphan transactions needs of the core on one server (`sweepPortsOf`): the
-- node of these scenarios has it (`TransferTypes.Core`), and so has the adapter of the main bench.
export type SweepCore = {
    host: KuraTypes.Host,
    services: ServiceTypes.Services,
    -- The quiet load of a tool (`KuraTypes.LoadMode`). Yields.
    loadQuiet: (id: KuraTypes.Id) -> (KuraTypes.Session?, string?),
    -- Saves and releases. Yields.
    release: (session: KuraTypes.Session) -> KuraTypes.SaveOutcome,
}

-- The unique items of one record in the specs of trades across instances (`createItemStore`).
export type Items = { items: { [string]: boolean } }

-- One instance of a server in those specs: a store of unique items, with the operations that put
-- an item in and take one out.
export type ItemStore = {
    store: KuraTypes.Store,
    slice: KuraTypes.Slice<Items>,
    put: KuraTypes.Operation<string, nil, Items>,
    take: KuraTypes.Operation<string, nil, Items>,
    -- Whether the record of `id` this server holds has `item`; nil when it holds no such record.
    holds: (id: KuraTypes.Id, item: string) -> boolean?,
}

-- The calls a server made to its data stores, by store name then by call ("UpdateAsync",
-- "RemoveAsync"), counted when they are made (`countStoreCalls`).
export type CallCounts = { [string]: { [string]: number } }

return nil
