-- Troubleshooting page: the order of a server's start.
local Inbox = require("../../../../modules/inbox")
local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")
local declareCoins = require("../recipes/coins")

return function(services: Kura.Services)
    --- page
    local store = Kura.createStore({ services = services, storeName = "mygame" }) -- shown: local store = Kura.createStore({ storeName = "mygame" })
    -- 1. Every module, then every slice, total and operation: no wait in between.
    local receipts = Receipts.create(store)
    local inbox = Inbox.create(store)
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
