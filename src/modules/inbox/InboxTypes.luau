-- Types of the transfers module (design 11.3): gifts, messages and anything else that passes from
-- one record to another, delivered exactly once (requirements T1, T3, E2, I1).
--
-- The module is a plug-in of the core and knows it only through `PlayerDataTypes.Host`, the
-- interface every module is built on (design 11.1). Sessions, results, pendings and what an
-- operation moved are the core's types; what is declared here is the module's own.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../../core/record/RecordTypes")

-- One transfer on its way: the stored shape of an entry of `outbox`, `inbox` and `parked`.
export type Delivery = {
    -- Source and target records, "<kind>/<key>".
    from: string,
    to: string,
    -- Per pair of source and target, counted up by the source from the creation time of its key
    -- in milliseconds, so a record created again after an erasure or a deletion numbers above its
    -- former self (X5, T3). Entries written before 2026-12-02 counted from 1.
    seq: number,
    -- The number of the entry of the pair before this one, 0 for the first: what the target must
    -- have applied for this one to be credited in its memory. Absent on an entry written before
    -- 2026-12-02, whose pair had no gap but a withdrawal: `seq - 1`.
    after: number?,
    -- Name of the credit operation, and what it is given.
    operation: string,
    args: unknown,
    -- Total name -> amount the debit took, measured, never declared.
    amounts: { [string]: number },
    -- Ids of the unique items the debit took (I1), sorted. Absent when it took none.
    uniques: { string }?,
}

-- Any handle that carries the name of a declared operation: the core's `Operation<A, R>` does.
export type OperationRef = { name: string }

export type TransferDefinition = {
    -- Unique in the game, "Feature.verb".
    name: string,
    -- Lowers the source. An operation that moves nothing makes a message.
    debit: OperationRef,
    -- Raises the target by what the debit took.
    credit: OperationRef,
    -- The channel of the core this kind of transfer goes through (`allow`), which the switch of
    -- that name closes (X1). "gifts" when absent.
    channel: string?,
}

export type Transfer = { name: string, debit: string, credit: string, channel: string }

export type Limits = {
    inboxMaxEntries: number,
    inboxMaxPerSender: number,
    outboxMaxEntries: number,
}

export type Config = {
    inboxMaxEntries: number?,
    inboxMaxPerSender: number?,
    outboxMaxEntries: number?,
}

-- What a deposit ended as. "Delivered": the entry is in the target's record, or was applied
-- there. "InboxFull": refused by a quota, to try again. "Erased": the target can never take
-- it. "Failed": the call failed or its answer could not be confirmed, to try again.
export type DepositOutcome = "Delivered" | "InboxFull" | "Erased" | "Failed"

-- What `deliverEntry` answers: how a deposit ended, or "Later": nothing failed, the confirmation
-- is not there yet.
export type DeliveryAnswer = DepositOutcome | "Later"

-- What the deposit transform decided on one value.
export type DepositDecision = "Added" | "AlreadyApplied" | "AlreadyThere" | "InboxFull" | "Erased" | "Corrupt"

-- What a credit did: applied, parked for good, or refused for now.
export type CreditOutcome = "Applied" | "Parked" | "Later"

-- The deliveries of one held source record.
export type Source = {
    session: PlayerDataTypes.Session,
    -- Keys of the outbox entries a saved write of this session carried, or the load found.
    durable: { [string]: boolean },
    -- Keys of the outbox entries this session sent and has not started to deliver: the only ones
    -- `withdraw` may take back (design 32.5).
    unsent: { [string]: boolean },
    pendings: { [string]: PlayerDataTypes.PendingControl<nil> },
    -- Per target: failed tries in a row, and the local clock before which it is not tried again.
    attempts: { [string]: number },
    retryAt: { [string]: number },
    -- Targets that can never take an entry.
    blocked: { [string]: boolean },
    running: boolean,
    -- Opened to wake the loop before its delay.
    wake: LibraryTypes.Gate<boolean>?,
    -- Something moved while the loop was not waiting: it looks again before it sleeps.
    stirred: boolean,
    -- A save was asked for the entries a saved write has not carried yet.
    saving: boolean,
}

export type State = {
    host: PlayerDataTypes.Host,
    -- Where an error of a listener or of a resumed thread goes: `report.fail` of the services, the
    -- port for a defect of the game or of the library.
    raise: (message: string) -> (),
    limits: Limits,
    transfers: { [string]: Transfer },
    -- By session id: the sources with entries to deliver.
    sources: { [string]: Source },
    -- By session id: `applied` as the key holds it for a record this server holds, from its
    -- load or its last saved write. A credit given in memory is confirmed against it.
    savedApplied: { [string]: { [string]: number } },
    -- The number before the first transfer of a new pair from the record `id` held here: the
    -- creation time of its key in milliseconds, 0 when no key info told it.
    firstSeq: (id: PlayerDataTypes.Id) -> number,
}

export type Inbox = {
    transfer: (definition: TransferDefinition) -> Transfer,
    send: (
        fromId: PlayerDataTypes.Id,
        toId: PlayerDataTypes.Id,
        transfer: Transfer,
        args: unknown
    ) -> PlayerDataTypes.Pending<nil>,
    -- Entries of a held record that could not be applied, by key. Empty when there are none.
    parked: (id: PlayerDataTypes.Id) -> { [string]: Delivery },
    -- Transfers of a held record not yet acknowledged, by key.
    outgoing: (id: PlayerDataTypes.Id) -> { [string]: Delivery },
    -- Takes back a transfer of `outgoing` that has not left the sender, and gives back what its
    -- debit took. Never yields. "TooLate" once its delivery started (design 32.5).
    withdraw: (id: PlayerDataTypes.Id, key: string) -> PlayerDataTypes.Result<nil>,
}

export type DepositSeen = {
    -- What the last run decided. Nil when the transform never ran.
    decision: DepositDecision?,
    -- The error of a run that threw.
    problem: string?,
}

export type Swept = {
    -- "Swept", or why nothing was done: the read failed, the key is absent, the value is not a
    -- record this build can hold, the record was erased, or a server holds it.
    outcome: "Swept" | "Unreadable" | "Absent" | RecordTypes.Problem | "Erased" | "Held",
    -- Entries confirmed in their target's record, and entries left for a later pass.
    delivered: number,
    waiting: number,
}

return nil
