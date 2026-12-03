-- Types of the store: what the synchronous calls answer inside the core, before the public table
-- gives them their typed shape (`KuraTypes.Result<R>`).

local ControlTypes = require("../control/ControlTypes")
local KuraTypes = require("../../KuraTypes")
local OperationTypes = require("../operations/OperationTypes")
local SliceTypes = require("../slices/SliceTypes")

-- The answer of a call on a session's memory, with its types erased.
export type Outcome = {
    ok: boolean,
    -- Set when not ok.
    reason: KuraTypes.Reason?,
    detail: unknown?,
    -- Set when ok: the new value of an update, the result of an operation.
    value: unknown,
    -- Set when one step of several was refused (`refuseStep`, A19).
    step: KuraTypes.StepRefusal?,
}

-- One change of a slice, ready to be kept: what `applyAll` gathers before it commits anything. A
-- slice several steps change is one change, from its value before the first to its value after
-- the last, told once (A19); `operation` names the last step that changed it, nil for an update,
-- and `args` are that step's arguments (A22).
export type Change = {
    slice: string,
    old: unknown,
    new: unknown,
    operation: string?,
    args: unknown,
}

-- What one step of `applySteps` runs, whatever its kind (`planStep`). `operation` is the declared
-- operation of an operation step, nil for an update step; `what` names the step in a report.
export type Planned = {
    slice: string,
    entry: SliceTypes.Entry,
    operation: OperationTypes.Entry?,
    run: OperationTypes.Run,
    args: unknown,
    writes: ControlTypes.Writes,
    what: string,
}

-- What an update step of `applyAll` moved, for the check that value leaves through operations
-- (`findEditLowered`, A3).
export type EditFlow = {
    slice: string,
    deltas: { [string]: number },
    -- Valuable name -> the unique ids that went out, sorted.
    uniquesOut: { [string]: { string } },
}

-- What `applySteps` does with steps that were accepted. "keep": they change memory and the
-- listeners are told, as `apply` does. "trial": nothing is kept and nobody is told; the answer
-- says whether they would be accepted now. "decided": kept, and no plug-in is asked whether value
-- may leave, because that move was decided earlier, by a prepare that a write made durable.
export type StepsMode = "keep" | "trial" | "decided"

-- The change of an update, with its types erased: the new value, or nil to change nothing.
export type Edit = (data: unknown) -> unknown

-- What one step of `applySteps` gave inside `callGame` (`runStep`): the run of the operation, the
-- check of its new value.
export type Ran = {
    outcome: OperationTypes.Outcome,
    -- Why the new value is not kept, when the slice refuses it.
    refusal: SliceTypes.CheckRefusal?,
    detail: string?,
}

-- What an update gave inside `callGame` (`runEdit`), before the core decides what to keep.
export type Edited = {
    written: OperationTypes.Written,
    -- False when the edit returned nil, or the value it was given (design 20.5).
    changed: boolean,
    refusal: SliceTypes.CheckRefusal?,
    detail: string?,
    -- What the update lowers, in words, when it lowers an amount or drops a unique item (35.7).
    lowered: string?,
}

-- What `bindPlayersAsync` tells a player it sends away.
export type PlayerMessages = {
    -- Shown to a player whose data could not be loaded.
    loadFailed: string,
    -- Shown to a player whose session was taken by another server.
    sessionLost: string,
}

-- Where one visit of a player stands in `bindPlayersAsync`. "loading": a load of this visit runs, or
-- waits for the reload of the library to answer first. "present": the player is here, with the
-- session in `session` or none (between a teleport that sent them and its outcome). "gone": the
-- visit ended; a load still running releases what it gets.
export type VisitPhase = "loading" | "present" | "gone"

-- One visit of a player: where it stands, and the session it holds.
export type Visit = { phase: VisitPhase, session: KuraTypes.Session? }

-- The calls of an instance for an admin, a test or the right to erasure (`createAdminApi`, A28).
export type AdminApi = {
    resetAsync: (id: KuraTypes.Id) -> KuraTypes.Result<KuraTypes.SaveOutcome>,
    eraseAsync: (id: KuraTypes.Id) -> KuraTypes.Result<nil>,
    readQuarantineAsync: (id: KuraTypes.Id) -> KuraTypes.Result<KuraTypes.QuarantineCopy?>,
    repairCorruptAsync: (id: KuraTypes.Id, record: unknown) -> KuraTypes.Result<nil>,
}

-- The calls of the records of a player beyond the profile, as `createRecordsApi` answers them,
-- with any `Reason` (N7).
export type RecordsCalls = {
    createRecordAsync: (id: KuraTypes.Id) -> KuraTypes.Result<KuraTypes.Session>,
    deleteRecordAsync: (id: KuraTypes.Id) -> KuraTypes.Result<nil>,
}

-- The calls of the store that yield and can be refused, each with the reasons of that call
-- (`createCheckedCalls`, A13): what the public table of `createStore` gives.
export type CheckedCalls = {
    loadAsync: (
        id: KuraTypes.Id,
        cancelled: (() -> boolean)?,
        mode: KuraTypes.LoadMode?
    ) -> KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>,
    viewAsync: (id: KuraTypes.Id) -> KuraTypes.ResultOf<KuraTypes.View, KuraTypes.ViewReason>,
    teleportAsync: (
        id: KuraTypes.Id,
        send: () -> (),
        cancelled: (() -> boolean)?
    ) -> KuraTypes.ResultOf<nil, KuraTypes.TeleportRefusal>,
    waitForLoadAsync: (
        id: KuraTypes.Id,
        maxSeconds: number?
    ) -> KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.WaitReason>,
    createRecordAsync: (id: KuraTypes.Id) -> KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.CreateRecordReason>,
    deleteRecordAsync: (id: KuraTypes.Id) -> KuraTypes.ResultOf<nil, KuraTypes.DeleteRecordReason>,
    resetAsync: (id: KuraTypes.Id) -> KuraTypes.ResultOf<KuraTypes.SaveOutcome, KuraTypes.ResetReason>,
    eraseAsync: (id: KuraTypes.Id) -> KuraTypes.ResultOf<nil, KuraTypes.EraseReason>,
    readQuarantineAsync: (
        id: KuraTypes.Id
    ) -> KuraTypes.ResultOf<KuraTypes.QuarantineCopy?, KuraTypes.QuarantineReason>,
    repairCorruptAsync: (id: KuraTypes.Id, record: unknown) -> KuraTypes.ResultOf<nil, KuraTypes.RepairReason>,
    exportAsync: (userId: number) -> KuraTypes.ResultOf<KuraTypes.PlayerExport, KuraTypes.ExportReason>,
    listVersionsAsync: (
        id: KuraTypes.Id,
        fromMs: number?,
        toMs: number?
    ) -> KuraTypes.ResultOf<{ KuraTypes.RecordVersion }, KuraTypes.VersionsReason>,
    restoreAsync: (
        id: KuraTypes.Id,
        atMs: number,
        options: KuraTypes.RestoreOptions?
    ) -> KuraTypes.ResultOf<KuraTypes.SaveOutcome, KuraTypes.RestoreReason>,
}

return nil
