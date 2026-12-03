-- The answers of the library (design 21): every reason a call of the core or of a module can fail
-- with, the one `Result` they are answered in, the observable state of what crosses a key, and
-- what a save did. Defined here once, and named by a game and by every module through
-- `KuraTypes`, which exports them under the same names.
local LibraryTypes = require("./libraries/LibraryTypes")

-- Every reason a call of the core or of a module can fail with (requirement A13): one closed
-- union, so a match on `result.reason` can end with a helper taking `never`
-- and both solvers report a missing case. A reason is added here, never as a plain string
-- elsewhere.
export type Reason =
    -- The core, on a call about a record.
    "NotLoaded" -- no session of this server holds the record
    | "Releasing" -- the record is being released
    | "Closing" -- the server is shutting down
    | "Refused" -- the edit or the operation returned nil; `detail` is its result
    | "NotConfirmed" -- value may not leave: the lease is not confirmed (A9)
    | "Busy" -- a transaction reserves the slice
    | "Closed" -- a switch or a plug-in blocks moves of value or the channel
    | "Limited" -- a rate limit (E6)
    | "Invalid" -- the value is not one the slice or the store accepts
    | "TooLarge" -- the value passes its size limit (E7)
    | "Duplicate" -- the id is there already: a slot that exists (`createRecordAsync`), an order (orders)
    | "SeveralRecords" -- the steps of `applyAll` name more than one record
    | "Raised" -- game code raised; `detail` is the `Failure` with its traceback
    | "Yielded" -- game code yielded where it must not (A12)
    | "UnknownOperation" -- a name this build does not declare (a module's `host.apply`)
    | "PluginFailed" -- the `changeBlocked` of a plug-in raised: the change is refused
    | "NotReserved" -- decided steps on a slice their plug-in does not reserve (`host.steps`)
    -- The core, on a load.
    | "Cancelled"
    | "Timeout"
    | "Corrupt"
    | "MissingField" -- a stored slice lacks a nested field of its default, without `reconcile` (A2)
    | "NewerData"
    | "MigrationFailed"
    | "UnknownKeys" -- opt-in (A21): the record holds a slice or a field this build does not declare
    | "Erased"
    | "Unresolved" -- a plug-in could not settle what the record held
    | "OtherMode" -- the record belongs to an instance of another mode (C3)
    | "Held" -- a quiet load found a holder that lives, or a session of this server (`LoadMode`)
    | "Left" -- the player left before their record was loaded (`waitForLoadAsync`)
    -- The core, on a view (A17).
    | "ReadFailed" -- the one read of a view raised or gave no answer in time: nothing was kept
    -- The core, on the records of a player (N7, N8).
    | "WrongKind" -- the slice belongs to another kind of record, or the kind is not declared
    | "NotListed" -- the index of the player's profile has no ready entry for the record
    | "TooMany" -- the player has as many records of that kind as the game allows; also a record
    -- that holds as many items on the ground as it keeps (drops), `detail` saying which
    -- The core, on a teleport (E9); `TeleportRefusal` says which reasons `teleportAsync` answers.
    | "SaveFailed" -- the write that saves and releases did not land: the session goes on
    | "SaveUnknown" -- that write may have landed: read-only until the next write tells
    | "NotOwned" -- another server took the record meanwhile
    | "SendFailed" -- `send` raised: the record was loaded again on this server
    | "ReloadFailed" -- `send` raised and the record could not be loaded again
    -- The modules: transfers (inbox) and drops.
    | "SameRecord"
    | "NoTarget"
    | "OutboxFull"
    | "SessionEnded"
    | "AlreadyDropped"
    | "NotOnGround"
    | "Withdrawn" -- the sender took the transfer back before it left (design 32.5)
    | "TooLate" -- the transfer has left the sender, or is not in its outbox: no withdrawal
    | "TooOld" -- the target forgot its sender and cannot tell whether it applied the transfer: it
    -- stays in the outbox of the sender for support, never credited twice (design 11.3)
    -- The orders module (design 33.1).
    | "OnHold" -- a support order holds the record: no value moves until a `lift` order
    | "NotGranted" -- a refund names a purchase the record never granted: recorded, nothing done
    -- The transactions module.
    | "Aborted" -- the transaction was aborted and nothing changed; `detail` says why

-- The reasons of each call of the core (requirement A13, the owner's decision of 2026-12-03, an idea
-- from DocumentService, credited in docs/requirements.md): a match on `result.reason` is offered
-- and checked against what that call can answer, never all of `Reason`. Each list is derived
-- from the paths of its call; `ReasonFormat` holds the same lists for the run-time check every
-- answer of the store goes through in tests (`narrowReason`), and `reasonsPerCall.spec` fails
-- when the two differ. A reason is added to a call here and in `ReasonFormat` together.

-- What a game's `allow` hook may answer (A14): a rate limit, a closed feature, a rule that says no.
export type AllowReason = "Limited" | "Closed" | "Refused"
-- What a plug-in's `moveBlocked`, `changeBlocked` or channel `allow` may answer (design 11.1): a
-- reservation of a transaction, a switch, a support hold, a rate limit.
export type BlockReason = "Busy" | "Closed" | "OnHold" | "Limited"
-- `slice.update`, and an `update` step's own refusals.
export type UpdateReason =
    "NotLoaded"
    | "Releasing"
    | "WrongKind"
    | "Busy"
    | "Closed"
    | "OnHold"
    | "PluginFailed"
    | "Limited"
    | "Refused"
    | "Raised"
    | "Yielded"
    | "Invalid"
    | "TooLarge"
-- `apply`: an update's reasons, an operation this build does not declare, and value that may not
-- leave the record now.
export type ApplyReason = UpdateReason | "UnknownOperation" | "NotConfirmed" | "Closing"
-- `applyAll`: an apply's reasons, and steps that name more than one record.
export type StepsReason = ApplyReason | "SeveralRecords"
-- What a load refuses with on any path that takes a record: `loadAsync` and the calls built on it.
export type AcquireReason =
    "Closing"
    | "Cancelled"
    | "Timeout"
    | "ReadFailed"
    | "Corrupt"
    | "MissingField"
    | "NewerData"
    | "MigrationFailed"
    | "Yielded"
    | "UnknownKeys"
    | "Erased"
    | "OtherMode"
    | "Held"
    | "Unresolved"
-- `loadAsync`: an acquisition's reasons, and a slot or member record the profile does not list.
export type LoadReason = AcquireReason | "WrongKind" | "NotLoaded" | "NotListed"
-- `waitForLoadAsync`: what the load it waits for refused with, the player who left, a time limit.
export type WaitReason = LoadReason | "Left"
-- `viewAsync` (A17): a load's reasons on what the one read found, the read budget, a failed read.
export type ViewReason =
    "Closing"
    | "Limited"
    | "ReadFailed"
    | "Corrupt"
    | "MissingField"
    | "NewerData"
    | "MigrationFailed"
    | "Yielded"
    | "UnknownKeys"
    | "Erased"
    | "OtherMode"
-- `createRecordAsync` (N7): the profile, the index, the quota, and the load of the new record.
export type CreateRecordReason = LoadReason | "Busy" | "Duplicate" | "TooMany" | "Raised" | "SaveFailed" | "SaveUnknown"
-- `deleteRecordAsync` (N7).
export type DeleteRecordReason =
    "WrongKind"
    | "Closing"
    | "NotLoaded"
    | "Busy"
    | "NotListed"
    | "Raised"
    | "SaveFailed"
    | "SaveUnknown"
-- `resetAsync` (A28): a quiet load and a release when no session is held here.
export type ResetReason = AcquireReason | "WrongKind" | "Releasing" | "Busy" | "SaveFailed" | "SaveUnknown"
-- `eraseAsync` (X5).
export type EraseReason = AcquireReason | "WrongKind" | "Busy" | "SaveFailed" | "SaveUnknown"
-- `readQuarantineAsync` (I4).
export type QuarantineReason = "Closing" | "ReadFailed"
-- `repairCorruptAsync` (I4).
export type RepairReason = "Closing" | "Invalid" | "SaveFailed" | "Held" | "Busy"
-- `exportAsync` (X5).
export type ExportReason = "Closing" | "MigrationFailed"
-- `listVersionsAsync` (X2).
export type VersionsReason = "Closing" | "ReadFailed"
-- `restoreAsync` (X2): a quiet load, the version read, and a release.
export type RestoreReason = AcquireReason | "WrongKind" | "Invalid" | "Busy" | "SaveFailed" | "SaveUnknown"

-- The answer of every call that can be refused, for the core and for every module (A6). The
-- match is on `reason`, never on the table: the old solver narrows a tag and not a table.
export type Result<R> = { ok: true, value: R } | { ok: false, reason: Reason, detail: unknown? }

-- The answer of one call of the core, whose reasons are `E` (`ResultOf<Session, LoadReason>`).
-- Its own type and not a default parameter of `Result`: the old solver widens a union of literals
-- given as the default of a type parameter to `string`. Code that handles the answer of any call
-- takes `E` as a generic of its own: a field of a table type is invariant under both solvers, so
-- a `ResultOf<R, LoadReason>` is not a `Result<R>`.
export type ResultOf<R, E> = { ok: true, value: R } | { ok: false, reason: E, detail: unknown? }

-- What `apply` answers (requirement A22): a `Result` whose success also carries `data`, the value
-- the operation left in its slice, frozen, what `read` answers right after.
export type ApplyResult<R, T> = { ok: true, value: R, data: T } | { ok: false, reason: ApplyReason, detail: unknown? }

-- What `applyAll` answers (requirements A19, A22): on success the results of the steps in order
-- and, in `data`, the value each step's slice was left with once every step was kept. The steps
-- are erased, so both lists hold `unknown`; a typed value comes from `read` or a single `apply`.
export type StepsResult =
    { ok: true, value: { unknown }, data: { unknown } }
    | {
        ok: false,
        reason: StepsReason,
        detail: unknown?,
        -- The step that refused, when one did: nil when the steps were refused as a whole (no
        -- session, several records, a reservation, or value that may not leave the record now).
        step: StepRefusal?,
    }

-- What `detail` holds when game code raised ("Raised"): the message and the stack of the place
-- that raised.
export type Failure = LibraryTypes.Failure

-- Why one step of `applyAll` was refused (requirement A19), with what the library knows of it:
--   "refused"  the operation's `run` returned nil: `result` is its second result, of the type the
--              operation declared, which the erased step cannot carry
--   "failed"   game code raised or yielded (`Raised`, `Yielded`): the failure, with its stack
--   "invalid"  the slice refused the new value (`Invalid`, `TooLarge`): what is wrong, in words
--   "rule"     a rule refused the step before it ran: an `allow` hook, or a slice of another
--              kind of record (`WrongKind`); `reason` says which
-- Each member has its own shape, so both solvers keep `kind` a literal; a match on it ends with
-- `exhaustiveMatch(cause.kind)`.
export type StepCause =
    { kind: "refused", result: unknown }
    | { kind: "failed", failure: Failure }
    | { kind: "invalid", message: string }
    | { kind: "rule" }

-- The step of `applyAll` that refused: its position in the list, the name of its operation (nil
-- for an update step), its slice, and why.
export type StepRefusal = { index: number, operation: string?, slice: string, cause: StepCause }

export type PendingStatus = "pending" | "done" | "failed" | "unresolved"

-- The observable state of something that crosses a key (requirement A6): a transfer, a
-- transaction. The modules make them; the core has nothing that crosses a key.
export type Pending<R> = {
    id: string,
    status: () -> PendingStatus,
    result: () -> Result<R>?,
    -- Yields until it settles.
    awaitAsync: () -> Result<R>,
    -- Calls `listener` once it settles, at once when it already has.
    settled: (listener: (result: Result<R>) -> ()) -> LibraryTypes.Cleanup,
}

-- Why `teleportAsync` did not send the player (requirement E9), by the step that stopped it:
--   "NotLoaded"     no session is held for the id
--   "Closing"       the server is shutting down
--   "Releasing"     a release or another teleport of the session is under way, or a release
--                   was asked for while the teleport was saving: the player is not sent
--   "Busy"          a plug-in still reserved a slice that has collectors (a transaction not
--                   decided yet) after a few seconds: nothing was written, the session goes on
--   "SaveFailed"    the write cannot have landed: the session goes on, and value can move again
--                   after its next confirmed save
--   "SaveUnknown"   the write may have landed: the profile stays read-only until the next write
--                   tells, then the session goes on, or the record is loaded again here
--   "NotOwned"      the record went to another server: the session is over
--   "SendFailed"    saved and released, then the teleport raised (`detail` is its error): the
--                   record was loaded again on this server
--   "ReloadFailed"  the same, and the record could not be loaded again: the player has no
--                   session here, which `sessionLost` announced
export type TeleportRefusal =
    "NotLoaded"
    | "Closing"
    | "Releasing"
    | "Busy"
    | "SaveFailed"
    | "SaveUnknown"
    | "NotOwned"
    | "SendFailed"
    | "ReloadFailed"

-- A pending with the function that settles it, for the module that made it.
export type PendingControl<R> = {
    pending: Pending<R>,
    -- Settles once; later calls do nothing.
    settle: (status: PendingStatus, result: Result<R>) -> (),
}

-- What a save did (requirement E1). `Failed` cannot have landed; `Unknown` may have.
export type SaveOutcome = "Saved" | "NotOwned" | "Failed" | "Unknown"

return nil
