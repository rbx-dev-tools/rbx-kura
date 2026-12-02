-- Sessions page: the one call that opens a session when a player joins and closes it when they
-- leave. `Kura` is the library as a script requires it; the spec hands one that runs on a server
-- of the memory world.
local TutorialTypes = require("../tutorial/TutorialTypes")

return function(Kura: TutorialTypes.Library)
    --- page
    local store = Kura.createStore({ storeName = "mygame" })
    local coins = store.slice({ key = "coins", default = { balance = 0 } })

    -- A player joins: their data is loaded and this server holds it.
    -- A player leaves: their data is saved one last time and let go.
    Kura.bindPlayersAsync(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.", -- shown if the load fails
        sessionLost = "You joined another server.", -- shown if another server takes the player
    })
    --- end
    return store, coins
end
