-- The signals of one instance (requirements A5, A9). A signal, never a callback given at
-- creation: any number of systems listen, and each gets its cleanup.
local PlayerDataTypes = require("../../PlayerDataTypes")
local createSignal = require("../../libraries/createSignal")

type Raise = (message: string) -> ()
type Id = PlayerDataTypes.Id

-- Each signal is instantiated through a typed variable: one solver does not infer the types a
-- signal carries from the field it is assigned to.
local createIdSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id> = createSignal
local createSavedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, PlayerDataTypes.SaveOutcome, number> =
    createSignal
local createResolvedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, number, PlayerDataTypes.SaveOutcome> =
    createSignal
local createMoveSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, boolean> = createSignal
local createReleasedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<Id, string> = createSignal
local createAppliedSignal: (raise: Raise, yielded: Raise?) -> PlayerDataTypes.Signal<PlayerDataTypes.Applied> =
    createSignal

-- `detectYields` (A12): a listener of `applied`, a public hook (A14), that yields is reported.
local function createSignals(raise: Raise, detectYields: boolean): PlayerDataTypes.PlayerDataSignals
    return {
        loaded = createIdSignal(raise, nil),
        saved = createSavedSignal(raise, nil),
        saveResolved = createResolvedSignal(raise, nil),
        canMoveValueChanged = createMoveSignal(raise, nil),
        sessionLost = createIdSignal(raise, nil),
        released = createReleasedSignal(raise, nil),
        applied = createAppliedSignal(raise, if detectYields then raise else nil),
    }
end

return createSignals
