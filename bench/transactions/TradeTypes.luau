-- Types of the transaction scenarios: the stories the transactions module is run through, one
-- seed at a time, and what is checked on the records they leave.
--
-- A scenario only sees a `Stage`. The servers run on the stand-in host (`bench/standin`), with
-- the transfers module beside the transactions, until the core has its plug-in interface on the
-- main branch; the stories and the checks then stay as they are. Each scenario runs with one of
-- two libraries: `ours`, the module of `src/modules/transactions`, and `naive`, a transaction
-- made of one write per record with no decision, which every scenario must catch.
local RecordTypes = require("../../src/core/record/RecordTypes")
local SimTypes = require("../sim/SimTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local TransferTypes = require("../transfers/TransferTypes")
local WorldTypes = require("../sim/WorldTypes")

export type Library = "ours" | "naive"

export type Pending = TransactionTypes.Pending<nil>

-- One simulated server: the node of the transfer scenarios (host, inbox, test game), with a
-- transaction on top.
-- What a spec changes about one server: the parts of the host the stand-in does not have, and the
-- limits of the module.
export type NodeOptions = {
    closing: (() -> boolean)?,
    allow: ((session: TransactionTypes.Session, channel: string) -> string?)?,
    maxParticipants: number?,
    abortSeconds: number?,
}

export type Node = {
    name: string,
    server: WorldTypes.Server,
    base: TransferTypes.Node,
    library: Library,
    -- Nil on a naive node.
    transactions: TransactionTypes.Transactions?,
    transact: (steps: { TransactionTypes.Step }) -> Pending,
    -- The sweep of orphan transactions, through short sessions on this server. Yields.
    sweep: (ids: { string }) -> TransactionTypes.SweepReport,
    -- The plug-in the module registered, for the hooks the stand-in never calls. Nil on a naive node.
    plugin: TransactionTypes.Plugin?,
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

return nil
