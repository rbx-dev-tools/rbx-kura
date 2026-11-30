-- The signals of one instance (requirements A5, A9). A signal, never a callback given at
-- creation: any number of systems listen, and each gets its cleanup.
local PlayerDataTypes = require("../../PlayerDataTypes")
local createSignal = require("../../libraries/createSignal")

type Raise = (message: string) -> ()
type Id = PlayerDataTypes.Id

-- Each signal is instantiated through a typed variable: one solver does not infer the types a
-- signal carries from the field it is assigned to.
local createIdSignal: (raise: Raise) -> PlayerDataTypes.Signal<Id> = createSignal
local createSavedSignal: (raise: Raise) -> PlayerDataTypes.Signal<Id, PlayerDataTypes.SaveOutcome, number> =
    createSignal
local createResolvedSignal: (raise: Raise) -> PlayerDataTypes.Signal<Id, number, PlayerDataTypes.SaveOutcome> =
    createSignal
local createExitsSignal: (raise: Raise) -> PlayerDataTypes.Signal<Id, boolean> = createSignal
local createReleasedSignal: (raise: Raise) -> PlayerDataTypes.Signal<Id, string> = createSignal
local createAppliedSignal: (raise: Raise) -> PlayerDataTypes.Signal<PlayerDataTypes.Applied> = createSignal

local function createSignals(raise: Raise): PlayerDataTypes.PlayerDataSignals
    return {
        loaded = createIdSignal(raise),
        saved = createSavedSignal(raise),
        saveResolved = createResolvedSignal(raise),
        exitsChanged = createExitsSignal(raise),
        sessionLost = createIdSignal(raise),
        released = createReleasedSignal(raise),
        applied = createAppliedSignal(raise),
    }
end

return createSignals
