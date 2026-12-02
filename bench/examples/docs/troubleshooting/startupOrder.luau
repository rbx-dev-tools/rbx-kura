-- Troubleshooting page: the order of a server's start.
local PlayerData = require("../../../../src")
local declareCoins = require("../recipes/coins")

return function(services: PlayerData.Services)
    --- page
    local playerData = PlayerData.createPlayerData({ services = services, game = "mygame", dataVersion = 1 }) -- shown: local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })
    -- 1. Every module, then every slice, total and operation: no wait in between.
    local receipts = PlayerData.createReceipts(playerData)
    local inbox = PlayerData.createInbox(playerData)
    local shared = declareCoins(playerData)
    -- 2. Only then load players. Without this line (or your own `loadAsync`), every call answers
    --    "NotLoaded" and `read` answers nil.
    PlayerData.bindPlayers(playerData, {
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })
    --- end
    return playerData, receipts, inbox, shared
end
