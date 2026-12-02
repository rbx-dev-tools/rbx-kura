-- Studio and testing page: a game's own test in Lune, with failures. Requiring this file runs it;
-- its spec requires it.
--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require("../vendor/rbx-playerdata/src")
local Testing = require("../../../../src/testing") -- shown: local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")

local USER = 1234567890
local world = Testing.createMemoryWorld()

local function startServer(jobId: string)
    local playerData = PlayerData.createPlayerData({ services = world.server(jobId), game = "mygame", dataVersion = 1 })
    return playerData, declareCoins(playerData)
end

local a, game = startServer("server-a")
assert(a.loadAsync(USER).ok, "loaded")
assert(a.apply(USER, game.earn, 100).ok, "earned")
local key = a.nameOf(USER).key

-- A save that lands and then raises: its outcome is unknown, and value cannot move.
world.failNext("UpdateAsync", key, "after")
assert(a.saveAsync(USER) == "Unknown", "unknown outcome")
assert(not a.canMoveValue(USER), "value waits")
assert(not a.apply(USER, game.spend, 10).ok, "no spending")
assert(a.saveAsync(USER) == "Saved", "the next save settles it")

-- An outage: the player keeps playing. Then it ends, and value moves again.
world.setOutage(true)
world.advance(60)
assert(a.apply(USER, game.earn, 1).ok, "gains go on")
assert(not a.canMoveValue(USER), "value waits")
world.setOutage(false)
world.advance(30)
assert(a.canMoveValue(USER), "value moves again")

-- A crash: the next server takes the record once the first stayed still for a whole lease.
world.stop("server-a")
local b, again = startServer("server-b")
local loaded = false
coroutine.wrap(function() -- this load waits, so it runs in a thread of its own
    loaded = b.loadAsync(USER).ok
end)()
world.advance(60)
assert(loaded, "taken over")
local held = b.read(USER, again.coins)
assert(held ~= nil and held.balance == 101, "nothing saved was lost")
assert(#world.failures == 0, table.concat(world.failures, "\n"))
--- end

return true
