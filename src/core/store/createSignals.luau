-- The signals of one instance (requirements A5, A9). A signal, never a callback given at
-- creation: any number of systems listen, and each gets its cleanup.
local KuraTypes = require("../../KuraTypes")
local createSignal = require("../../libraries/createSignal")

type Raise = (message: string) -> ()
type Id = KuraTypes.Id

-- Each signal is instantiated through a typed variable: one solver does not infer the types a
-- signal carries from the field it is assigned to.
local createIdSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id> = createSignal
local createLoadedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, boolean, number> = createSignal
local createSavedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, KuraTypes.SaveOutcome, number> =
    createSignal
local createResolvedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, number, KuraTypes.SaveOutcome> =
    createSignal
local createMoveSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, boolean> = createSignal
local createReleasedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, string, KuraTypes.EndReason> =
    createSignal
local createClosingSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<()> = createSignal
local createCorruptSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, string, boolean> = createSignal
local createAppliedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<KuraTypes.Applied> = createSignal
local createHealthSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<KuraTypes.Health> = createSignal
local createRefusedSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<Id, string, KuraTypes.Reason> =
    createSignal
local createProblemSignal: (raise: Raise, yielded: Raise?) -> KuraTypes.Signal<KuraTypes.Problem> = createSignal

-- `detectYields` (A12): the library fires every signal synchronously with what it tells, so a
-- listener that yields is reported and stopped there, whichever signal it listens to.
local function createSignals(raise: Raise, detectYields: boolean): KuraTypes.StoreSignals
    local yielded: Raise? = if detectYields then raise else nil
    return {
        loaded = createLoadedSignal(raise, yielded),
        saved = createSavedSignal(raise, yielded),
        saveResolved = createResolvedSignal(raise, yielded),
        canMoveValueChanged = createMoveSignal(raise, yielded),
        sessionLost = createIdSignal(raise, yielded),
        released = createReleasedSignal(raise, yielded),
        applied = createAppliedSignal(raise, yielded),
        closing = createClosingSignal(raise, yielded),
        healthChanged = createHealthSignal(raise, yielded),
        corrupt = createCorruptSignal(raise, yielded),
        beforeSaveRefused = createRefusedSignal(raise, yielded),
        problem = createProblemSignal(raise, yielded),
    }
end

return createSignals
