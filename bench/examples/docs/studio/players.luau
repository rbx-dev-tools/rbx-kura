-- Studio and testing page: a game's own test of its player loader in Lune, through the players of
-- the memory world. Requiring this file runs it; its spec requires it.
--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require("../vendor/rbx-playerdata/src")
local Testing = require("../../../../src/testing") -- shown: local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")

local USER = 1234567890
local world = Testing.createMemoryWorld()
local services = world.server("server-a") -- its players port is `world.players("server-a")`
local playerData = PlayerData.createPlayerData({ services = services, game = "mygame", dataVersion = 1 })
local game = declareCoins(playerData)
PlayerData.bindPlayers(playerData, {
    loadFailed = "Your data could not be loaded. Please rejoin.",
    sessionLost = "You joined another server.",
})

local players = world.players("server-a")
players.join(USER) -- PlayerAdded: bindPlayers loads the profile
assert(playerData.forPlayer({ UserId = USER }).apply(game.earn, 25).ok, "earned")
players.leave(USER) -- PlayerRemoving: bindPlayers saves and releases it
assert(playerData.sessionOf(USER) == nil, "released")

-- The same player on another server finds what the first one saved.
local servicesB = world.server("server-b")
local b = PlayerData.createPlayerData({ services = servicesB, game = "mygame", dataVersion = 1 })
local again = declareCoins(b)
PlayerData.bindPlayers(b, { loadFailed = "Rejoin.", sessionLost = "Moved." })
world.players("server-b").join(USER)
local held = b.read(USER, again.coins)
assert(held ~= nil and held.balance == 25, "saved at the departure")
assert(#players.kicks == 0, table.concat(players.kicks, "\n"))
assert(#world.failures == 0, table.concat(world.failures, "\n"))
--- end

return true
