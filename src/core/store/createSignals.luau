-- The signals of one instance (requirements A5, A9). A signal, never a callback given at
-- creation: any number of systems listen, and each gets its cleanup.
local PlayerDataTypes = require("../../PlayerDataTypes")
local createSignal = require("../../libraries/createSignal")

type Raise = (message: string) -> ()
type Id = PlayerDataTypes.Id

-- Each signal is instantiated through a typed variable: one solver does not infer the types a
-- signal carries from the field it is assigned to.
local createIdSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id> = createSignal
local createLoadedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, boolean, number> = createSignal
local createSavedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, PlayerDataTypes.SaveOutcome, number> =
    createSignal
local createResolvedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, number, PlayerDataTypes.SaveOutcome> =
    createSignal
local createMoveSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, boolean> = createSignal
local createReleasedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, string, PlayerDataTypes.EndReason> =
    createSignal
local createClosingSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<()> = createSignal
local createCorruptSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, string> = createSignal
local createAppliedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<PlayerDataTypes.Applied> =
    createSignal
local createHealthSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<PlayerDataTypes.Health> =
    createSignal

-- `detectYields` (A12): the library fires every signal synchronously with what it tells, so a
-- listener that yields is reported and stopped there, whichever signal it listens to.
local function createSignals(raise: Raise, detectYields: boolean): PlayerDataTypes.PlayerDataSignals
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
    }
end

return createSignals
