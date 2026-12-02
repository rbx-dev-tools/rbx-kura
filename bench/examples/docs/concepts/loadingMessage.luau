-- Sessions page: where a player's data stands on this server, read with no request, for a loading
-- screen.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(
    store: Kura.Store,
    player: DocsTypes.Player,
    showMessage: (player: DocsTypes.Player, text: string) -> ()
)
    --- page
    local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(player.UserId)
    if state == "Loading" and phase == "Waiting" then
        showMessage(player, "Saving your data on your previous server...")
    end
    --- end
    return state, phase
end
