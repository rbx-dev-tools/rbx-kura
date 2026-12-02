-- Troubleshooting page: the order of a server's start.
local Kura = require("../../../../src")
local declareCoins = require("../recipes/coins")

return function(services: Kura.Services)
    --- page
    local store = Kura.createStore({ services = services, game = "mygame", dataVersion = 1 }) -- shown: local store = Kura.createStore({ game = "mygame", dataVersion = 1 })
    -- 1. Every module, then every slice, total and operation: no wait in between.
    local receipts = Kura.createReceipts(store)
    local inbox = Kura.createInbox(store)
    local shared = declareCoins(store)
    -- 2. Only then load players. Without this line (or your own `loadAsync`), every call answers
    --    "NotLoaded" and `read` answers nil.
    Kura.bindPlayers(store, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })
    --- end
    return store, receipts, inbox, shared
end
