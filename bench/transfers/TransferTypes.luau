-- Types of the transfer scenarios: the stories the transfers module and the dropped items are run
-- through, one seed at a time, and what is checked on the records they leave.
--
-- A scenario only sees a `Stage`. The stage puts each server on the core of the library
-- (`createCore`), with the transfers and the dropped items built on it as a game builds them.
local DropTypes = require("../../modules/drops/DropTypes")
local InboxTypes = require("../../modules/inbox/InboxTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")

export type Pending = KuraTypes.Pending<nil>

-- A slice and an operation of the test game, with their types erased: the game reads its records
-- back as `unknown` and narrows them itself.
export type SliceDefinition = {
    key: string,
    default: unknown,
    valuables: { [string]: KuraTypes.Valuable<unknown> }?,
}

export type OperationDefinition = {
    name: string,
    slice: string,
    -- Pure. Nil refuses, and the second result then says why.
    run: (data: unknown, args: unknown) -> (unknown, unknown),
}

-- The core of the library on one simulated server, and what a test game asks of it by name.
export type Core = {
    host: KuraTypes.Host,
    services: ServiceTypes.Services,
    -- What `report.count` received, by name, and what `report.warn` received, in order.
    counters: { [string]: number },
    warnings: { string },
    slice: (definition: SliceDefinition) -> (),
    operation: (definition: OperationDefinition) -> KuraTypes.Operation<unknown, unknown>,
    -- A `beforeSave` collector of a declared slice: what it returns replaces the slice, nil
    -- changes nothing.
    collect: (slice: string, collect: (id: KuraTypes.Id, data: unknown) -> unknown) -> (),
    -- Loads a record and takes its session. Yields. Nil when the load failed.
    load: (id: KuraTypes.Id) -> KuraTypes.Session?,
    -- The same as a tool does it (`KuraTypes.LoadMode`, "quiet"): no holder is asked for
    -- its record. Yields. Nil with the reason when the record was not taken.
    loadQuiet: (id: KuraTypes.Id) -> (KuraTypes.Session?, string?),
    -- Saves and releases. Yields.
    release: (session: KuraTypes.Session) -> KuraTypes.SaveOutcome,
    save: (session: KuraTypes.Session) -> KuraTypes.SaveOutcome,
    -- The value of a slice of a held record, nil when no session is held.
    read: (id: KuraTypes.Id, slice: string) -> unknown,
    apply: (id: KuraTypes.Id, operation: string, args: unknown) -> KuraTypes.Moved,
    canMoveValue: (id: KuraTypes.Id) -> boolean,
}

-- One simulated server with the library and the test game on it.
export type Node = {
    name: string,
    server: WorldTypes.Server,
    core: Core,
    store: KuraTypes.Store,
    -- The signals of the instance.
    signals: KuraTypes.StoreSignals,
    inbox: InboxTypes.Inbox,
    drops: DropTypes.Drops,
    orders: OrdersTypes.Orders,
    gift: InboxTypes.Transfer,
    -- A gift whose credit only the servers made with `knowsBonus` can apply.
    bonus: InboxTypes.Transfer,
    hand: InboxTypes.Transfer,
    letter: InboxTypes.Transfer,
    items: DropTypes.Kind<unknown>,
    -- The sessions this server took, by user id.
    sessions: { [number]: KuraTypes.Session },
}

export type NodeOptions = {
    -- False for a server whose build does not declare the credit of a bonus.
    knowsBonus: boolean?,
    limits: InboxTypes.Config?,
    -- The bounds of the orders module, when not the defaults.
    orders: OrdersTypes.Config?,
    -- Items one record may have on the ground at once, when not the default.
    maxItems: number?,
    -- True for a server whose instances read its request budget as on Roblox (the budget port of
    -- `createNodeServices`) and share one write window; without it nothing waits for the budget.
    budget: boolean?,
    -- The renewal period of its instance (option `renewSeconds`), the default when nil.
    renewSeconds: number?,
}

-- What a scenario script works with. It runs as the director thread of the world. Every action
-- is refused, with nil or false, when its server is not running.
export type Stage = {
    world: WorldTypes.World,
    random: SimTypes.Prng,
    nodes: { Node },
    -- Every transfer a story started, for the check of what its `Pending` said.
    started: { Pending },
    node: (name: string, options: NodeOptions?) -> Node,
    sleep: (seconds: number) -> (),
    -- Starts the load of a player's record on a server; `joined` waits for it.
    join: (node: Node, userId: number) -> (),
    joined: (node: Node, userId: number, timeout: number) -> boolean,
    -- Starts the save that releases the player's record.
    leave: (node: Node, userId: number) -> (),
    mint: (node: Node, userId: number, amount: number) -> boolean,
    gift: (node: Node, from: number, to: number, amount: number) -> Pending?,
    bonus: (node: Node, from: number, to: number, amount: number) -> Pending?,
    letter: (node: Node, from: number, to: number) -> Pending?,
    -- Creates a unique item in a player's bag and returns its id.
    mintItem: (node: Node, userId: number) -> string?,
    hand: (node: Node, from: number, to: number, item: string) -> Pending?,
    drop: (node: Node, userId: number, item: string) -> boolean,
    pickUp: (node: Node, userId: number, item: string) -> Pending?,
}

-- How `createPurgeStory` breaks the purge on purpose, for the specs that show it is caught.
export type PurgeBite = "none" | "early" | "noFloor"

export type Scenario = {
    name: string,
    -- One line for the tables of the documentation.
    summary: string,
    -- Requirement ids the scenario is there for.
    proves: { string },
    -- The quotas every server of the run is made with, when not the defaults. The checker holds
    -- every committed write to them.
    limits: InboxTypes.Config?,
    run: (stage: Stage) -> (),
}

-- A quota seen broken in a committed write, during the run.
export type QuotaBreach = { t: number, key: string, detail: string }

export type RunResult = {
    scenario: string,
    seed: number,
    world: WorldTypes.World,
    started: { Pending },
    quotaBreaches: { QuotaBreach },
    -- False when the records were not all delivered and released within the time given to rest.
    rested: boolean,
    -- What the servers counted through `report.count`, summed over the run.
    counters: { [string]: number },
    seconds: number,
    steps: number,
}

-- One stored record, as the checker reads it.
export type Stored = {
    name: string,
    record: RecordTypes.Record,
    sent: { [string]: number },
    applied: { [string]: number },
    -- The highest number the record forgot from `applied` (design 11.3), 0 when none.
    appliedFloor: number,
    outbox: { [string]: InboxTypes.Delivery },
    inbox: { [string]: InboxTypes.Delivery },
    parked: { [string]: InboxTypes.Delivery },
}

-- An entry that is neither applied nor lost: in an outbox with no confirmed deposit, in an inbox
-- not yet credited, or parked.
export type InTransit = { entry: InboxTypes.Delivery, where: "outbox" | "inbox" | "parked" }

export type Violation = { id: string, rule: string, detail: string }

export type Report = {
    violations: { Violation },
    -- Counts of the run, for the summary of a sweep.
    transfers: number,
    delivered: number,
    inTransit: number,
    parked: number,
    records: number,
    -- Transfers refused at once, by reason, and what the servers counted.
    refused: { [string]: number },
    counters: { [string]: number },
}

export type BagTransfers = { hand: InboxTypes.Transfer, items: DropTypes.Kind<unknown> }

export type CoinTransfers = { gift: InboxTypes.Transfer, bonus: InboxTypes.Transfer }

return nil
