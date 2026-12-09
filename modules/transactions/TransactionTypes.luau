-- Types of the transactions module (design 11.4): a change to several records that happens in all
-- of them or in none (requirements T2, T6). In version 1 every participant is a record the
-- coordinating server holds.
--
-- The module is a plug-in of the core and knows it only through `Kura.Host`, the
-- interface every module is built on (design 11.1). Sessions, results, pendings, steps and the
-- plug-in itself are the core's types; what is declared here is the module's own. The decision
-- key lives outside the records, behind `DecisionStore`: the built-in one over the data store port
-- of the instance (`createDecisionStore`), or one the game gives.
local Kura = require("./roblox_packages/Kura")

-- Any handle that carries the name of a declared operation: the core's `Operation<A, R>` does.
export type OperationRef = { name: string }

-- The decision key of each transaction, by transaction id: one store, written by compare and set.
-- Every call yields and may throw, as the service does.
export type DecisionStore = {
    -- `UpdateAsync`: `transform` is pure, may run several times, and returning nil writes nothing.
    update: (id: string, transform: (stored: unknown) -> unknown) -> (),
    -- `RemoveAsync`.
    remove: (id: string) -> (),
    -- What the service holds now, never a cached value.
    read: (id: string) -> unknown,
}

export type DecisionState = "committed" | "aborted"

-- What a decision key answers when a decision is asked of it (`decideTransform`): the decision it
-- holds, or why it holds none this server may use. "unreadable": a value this build cannot read as
-- one (a later format of the decision, or a store the game gave that holds something else).
-- "mismatched": the decision of other participants, another transaction under the same id. That
-- value is never written over: the transaction stays undecided here, as a pending state this
-- build cannot read stays in its record (`readZone`).
export type Answer = DecisionState | "unreadable" | "mismatched"

-- The problem the records of a transaction with no decision report (X8, `undecidedProblem`): a
-- table, since the old solver widens a string literal returned among several values.
export type Undecided = { kind: Kura.ProblemKind, detail: string }

-- The stored shape of a decision key (design 11.4).
export type Decision = {
    state: DecisionState,
    -- Record names, sorted.
    participants: { string },
    acknowledged: { [string]: boolean },
    -- The server that decided, and its wall clock then: for people and tools, never compared.
    by: string,
    at: number,
}

-- What a record keeps of a transaction it resolved.
export type Outcome = "applied" | "aborted"

-- The future state of one participant, stored beside the current one: the steps that make it
-- from the slices they reserve. Stored as steps and not as values so that a credit merged into a
-- reserved slice meanwhile is kept (spec/broken/Transfer_MergeDuringPending).
export type Prepared = {
    id: string,
    participants: { string },
    steps: { Kura.NamedStep },
    -- The slices reserved until the decision.
    slices: { string },
    -- The server that started the transaction: its id is "<job id>.<n>", and this is the id up to
    -- its last ".", read back from it and never stored (design 38.3).
    by: string,
    at: number,
}

export type Recorded = { outcome: Outcome, n: number }

-- One outcome a record keeps, for a tool (`listAsync`): all the key holds of a resolved trade.
export type PastTrade = {
    -- The trade's id: the `id` of the `Pending` that `transact` answered.
    id: string,
    outcome: Outcome,
    -- Its rank among the outcomes the record ever recorded, from 1: the higher, the more recent.
    n: number,
}

-- What the key of a record holds of its trades, for a tool (`listAsync`).
export type TradesView = {
    -- The outcomes the record keeps (`outcomesKept`, the most recent), the oldest first.
    resolved: { PastTrade },
    -- How many outcomes the record ever recorded, those no longer kept included.
    count: number,
    -- The trade in the middle, waiting for its decision: its id, participants and steps.
    pending: Prepared?,
    -- A pending trade this build cannot read (another build stored it), as the key holds it.
    foreign: unknown?,
}

-- The zone `tx` of a record, as a write of its owner stores it (design 38.3).
export type Zone = {
    -- The pending transaction of the record: its future state, or the stored value this build
    -- could not read as one, put back as it was.
    pending: unknown,
    -- The last outcomes, by transaction id: `n` for an applied one, `-n` for an aborted one, `n`
    -- from 1. `n` orders them: the oldest are dropped first. How many outcomes the record ever
    -- recorded is not stored: it is the highest `n` kept, since the most recent is always kept.
    resolved: { [string]: number },
}

-- The same zone once read, from a key or from the memory of a session: what the key held at the
-- last saved write, and what the next write is asked to do. `prepare` and `resolve` are never
-- stored.
export type Memory = {
    pending: Prepared?,
    -- A stored pending state this build cannot read (another build wrote it), as the key holds
    -- it. It is carried through every write untouched, and the record is not served: dropping it
    -- would lift the lock of a transaction without its abort.
    foreign: unknown?,
    resolved: { [string]: Recorded },
    count: number,
    prepare: Prepared?,
    resolve: { id: string, outcome: Outcome }?,
}

-- Where one participant stands, in the order it goes through:
--   "reserved"  its steps were accepted and its slices are reserved; no write was asked for
--   "prepared"  a save may have carried its prepare; no decision is known here
--   "decided"   the decision is known and is not in memory yet: the steps were refused for a
--               reason that passes, and are tried again after every saved write
--   "applying"  the module is applying the steps: the core lets them through the reservation,
--               which stands for everything else, a listener of the steps included
--   "asked"     the resolution is in memory, and the next write is asked to record it: the
--               reservation is over, since nothing is left to apply
--   "resolved"  a saved write of the session found or recorded the outcome: the hold is over
-- A participant whose release began before the decision gets it in memory all the same, for the
-- release to carry (it waits for the reservation), and no write of its own. Once its session
-- ended it goes to "decided" with the decision, and its next owner resolves the record.
export type Phase = "reserved" | "prepared" | "decided" | "applying" | "asked" | "resolved"

-- One instance of the group the module runs over (design 36.2): its host, the plug-in the module
-- registered on that host (the core runs decided steps only for the very table a host
-- registered), and the prefix of the names of its records as participants: "" for the first
-- instance, "<storeName>:" for any other (design 36.4).
export type Member = {
    host: Kura.Host,
    plugin: Kura.Plugin,
    prefix: string,
}

-- Where a participant is: the instance that holds it and its record name there.
export type Place = { member: Member, record: string }

-- The steps of a transaction routed to their instances (design 36.3): the participants, by name
-- in name order, the steps of each in the order given, and where each one is.
export type Routed = {
    participants: { string },
    steps: { [string]: { Kura.NamedStep } },
    places: { [string]: Place },
}

-- One participant of a transaction this server is working on: the reservation of its slices.
export type Hold = {
    -- The instance of the group that holds the record, and the record's name as a participant
    -- (design 36.4): every write and every acknowledgement of this participant goes through them.
    member: Member,
    name: string,
    session: Kura.Session,
    prepared: Prepared,
    phase: Phase,
    -- The decision, from "decided" on. An abort ends the reservation whatever the phase.
    decision: DecisionState?,
    -- What a saved write of the session found or recorded for the transaction: set with "resolved".
    found: Outcome?,
    -- The transaction it belongs to, when this server coordinates it.
    run: Run?,
}

-- One transaction this server coordinates.
export type Run = {
    id: string,
    participants: { string },
    holds: { Hold },
    control: Kura.PendingControl<nil>,
    -- True once the `Pending` settled.
    reported: boolean,
    -- True once the coordinator acknowledged what it resolved: a record resolved later is
    -- acknowledged on its own.
    finished: boolean,
}

export type Limits = {
    abortSeconds: number,
    outcomesKept: number,
    maxParticipants: number,
}

-- The values a limit of the config takes (`resolveLimits`): from `low` to `high`, both included,
-- and only whole numbers when `whole`.
export type LimitRange = { low: number, high: number, whole: boolean }

export type State = {
    -- The host of the first instance: its services, its clock, its decision store.
    host: Kura.Host,
    -- The plug-in the module registered on it: what the core runs its decided steps for.
    plugin: Kura.Plugin,
    -- Every instance of the group, the first one first (design 36.2).
    members: { Member },
    decisions: DecisionStore,
    -- The name of the data store of the built-in decision store; nil when the game gave its own.
    decisionStore: string?,
    raise: (message: string) -> (),
    limits: Limits,
    -- By session id.
    holds: { [string]: Hold },
    -- Transactions whose coordinator thread has not finished.
    active: number,
}

export type Config = {
    -- Where the decisions are written. When absent, the built-in store: a data store of the
    -- instance named by the naming function, "<game>.decisions.<env>.v<n>" (design 11.4).
    -- Never changed while a record may hold a pending transaction: its next load asks this store
    -- for the abort, and nothing tells it the trade was decided in another (design 36.6).
    decisions: DecisionStore?,
    -- The name of the built-in decision store, chosen by the game and used as is (N3), with the
    -- characters of `storeName`. Absent: `<storeName>.decisions`. Unused with `decisions`. Never
    -- changed while a record may hold a pending transaction, as `decisions`.
    storeName: string?,
    -- How long a coordinator may take to prepare before it asks for the abort, in seconds: from 1
    -- to 300, 20 when absent. Each limit out of its range makes `create` raise.
    abortSeconds: number?,
    -- How many outcomes of resolved transactions a record remembers: a whole number from 1 to 100,
    -- 20 when absent.
    outcomesKept: number?,
    -- The most records one transaction may change: a whole number from 1 to 32, 4 when absent.
    maxParticipants: number?,
    -- The other instances of this server a trade may take participants from (design 36): a store
    -- of worlds, of chests, of anything. One module over all of them, with one decision store,
    -- the first instance's; each step goes to the instance that declares its operation. Every
    -- server of the game must create the same group, and a group never changes while one of its
    -- records may hold a pending transaction.
    instances: { Kura.Store }?,
}

export type Transactions = {
    -- One step, for the list `transact` takes: a named operation of the game on the record of
    -- `id`, and what it is given, checked against the operation's own argument. A record may keep
    -- the step until its next load, on a later version of the game: the operation stays declared
    -- under this name and keeps accepting these arguments (docs/modules/trades.md).
    step: <A, R, T>(
        id: Kura.Id,
        operation: Kura.Operation<A, R, T>,
        args: A
    ) -> Kura.OperationStep,
    -- All the steps or none of them. Never yields: the `Pending` settles later.
    transact: (steps: { Kura.OperationStep }) -> Kura.Pending<nil>,
    -- What the records of a transaction hold about it, read fresh. Yields. For a transaction that
    -- settled as `unresolved`.
    outcomeAsync: (id: string, ids: { Kura.Id }) -> Outcome?,
    -- What the key of the record of `id` holds of its trades, read fresh, never the cache: the
    -- outcomes it keeps and the trade in the middle. In the first instance of the group. Yields.
    listAsync: (id: Kura.Id) -> Kura.Result<TradesView>,
    -- Whether a transaction reserves a slice of a held record now.
    busy: (id: Kura.Id, slice: string?) -> boolean,
}

-- What the sweep of orphan transactions works with (requirement T6): the decision keys, and a
-- short session on a record through the normal load of a host this module is registered on.
export type SweepPorts = {
    decisions: DecisionStore,
    -- Loads a record and takes its session. Yields. Nil with "Erased" for an erased record; nil
    -- with any other reason when the record cannot be taken now (a live server holds it).
    --
    -- The contract of a tool, which must never disturb a live server: `open` writes no release
    -- request, and takes a record somebody holds only by a write that is conditional, inside its
    -- transform, on the owner being exactly the one it watched stay still for a whole lease and
    -- its margin. Reading the owner and then calling a plain load is not that: a holder that
    -- renews between the two is asked for its record with players on it. `loadAsync` with the
    -- mode "quiet" keeps this contract, and is what an `open` calls.
    open: (record: string) -> (Kura.Session?, string?),
    -- Saves and releases. Yields.
    close: (session: Kura.Session) -> (),
    zone: (session: Kura.Session, name: string) -> unknown,
    wait: (seconds: number) -> number,
}

-- What became of one decision key in a sweep: removed, left for a later sweep, or absent when read.
export type SweepResult = "removed" | "left" | "absent"

export type SweepReport = {
    -- Decision keys removed, left for a later sweep, and absent when read.
    removed: { string },
    left: { string },
    absent: { string },
}

return nil
