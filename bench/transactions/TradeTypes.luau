-- Types of the transaction scenarios: the stories the transactions module is run through, one
-- seed at a time, and what is checked on the records they leave.
--
-- A scenario only sees a `Stage`. The servers run on the core of the library (the node of the
-- transfer scenarios), with the transfers module beside the transactions. Each scenario runs with
-- one of two libraries: `ours`, the module of `src/modules/transactions`, and `naive`, a
-- transaction made of one write per record with no decision, which every scenario must catch.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SimTypes = require("../sim/SimTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local TransferTypes = require("../transfers/TransferTypes")
local WorldTypes = require("../sim/WorldTypes")

export type Library = "ours" | "naive"

export type Pending = PlayerDataTypes.Pending<nil>

-- What a spec changes about one server: a plug-in beside the module that closes a channel
-- (`allow`) or the moves of value (`moveBlocked`) as the switches do, the members of the host the
-- module is given (`host` replaces them in place), and the limits of the module.
export type NodeOptions = {
    allow: ((session: PlayerDataTypes.Session, channel: string) -> PlayerDataTypes.Reason?)?,
    moveBlocked: ((session: PlayerDataTypes.Session, slice: string?) -> PlayerDataTypes.Reason?)?,
    host: ((host: PlayerDataTypes.Host) -> ())?,
    maxParticipants: number?,
    abortSeconds: number?,
}

-- One simulated server: the node of the transfer scenarios (core, inbox, test game), with a
-- transaction on top.
export type Node = {
    name: string,
    server: WorldTypes.Server,
    base: TransferTypes.Node,
    library: Library,
    -- The module and its state, for specs. Nil on a naive node.
    transactions: TransactionTypes.Transactions?,
    state: TransactionTypes.State?,
    transact: (steps: { PlayerDataTypes.OperationStep }) -> Pending,
    -- The sweep of orphan transactions, through short sessions on this server. Yields.
    sweep: (ids: { string }) -> TransactionTypes.SweepReport,
    -- The plug-in the module registered, for a spec that calls a hook itself. Nil on a naive node.
    plugin: PlayerDataTypes.Plugin?,
}

-- One trade a story started: an item against coins.
export type Trade = {
    -- The id of the coins leg, unique in the run.
    id: string,
    seller: number,
    buyer: number,
    item: string,
    price: number,
    pending: Pending,
}

export type Violation = { id: string, rule: string, detail: string }

-- What a scenario script works with. It runs as the director thread of the world. Every action
-- is refused, with nil or false, when its server is not running.
export type Stage = {
    world: WorldTypes.World,
    random: SimTypes.Prng,
    library: Library,
    nodes: { Node },
    trades: { Trade },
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

-- A write that changed the owned data of a record and did not come from its owner.
export type OwnerBreach = { t: number, key: string, detail: string }

export type RunResult = {
    scenario: string,
    library: Library,
    seed: number,
    world: WorldTypes.World,
    trades: { Trade },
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

-- One change of one place of a file of `src/modules/transactions` that a spec must catch. `old`
-- is plain text found exactly once in the file; `model` names the broken variant of spec/broken
-- the mutant is the Luau form of.
export type Mutant = { file: string, old: string, new: string, model: string? }

-- What the sweep of orphan transactions needs of the core on one server (`sweepPortsOf`): the
-- node of these scenarios has it (`TransferTypes.Core`), and so has the adapter of the main bench.
export type SweepCore = {
    host: PlayerDataTypes.Host,
    services: ServiceTypes.Services,
    -- The quiet load of a tool (`PlayerDataTypes.LoadMode`). Yields.
    loadQuiet: (id: PlayerDataTypes.Id) -> (PlayerDataTypes.Session?, string?),
    -- Saves and releases. Yields.
    release: (session: PlayerDataTypes.Session) -> PlayerDataTypes.SaveOutcome,
}

return nil
