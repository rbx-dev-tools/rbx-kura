-- Studio and testing page: a game keeps a record its previous version saved, and checks that the
-- version it is about to publish still loads it. Requiring this file runs it; its spec requires it.
--- page
local Kura = require("../../../../src") -- shown: local Kura = require("../roblox_packages/Kura")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

local USER = 1234567890

-- Copied from a record the previous version saved, and never edited again.
local OLD_RECORD = {
    format = 2,
    data = { coins = { balance = 250 } },
    meta = { owner = { epoch = 1, renewCount = 0 } },
}

local world = Testing.createMemoryWorld()
local store = Kura.createStore({ services = world.server("server-a"), storeName = "mygame" })
local game = declareCoins(store) -- the declarations of the version you are about to publish
local name = store.nameOf(USER)
world.put(name.store, name.key, OLD_RECORD)

local loaded = store.loadAsync(USER)
assert(loaded.ok, if loaded.ok then "" else `{loaded.reason}: {tostring(loaded.detail)}`)
local held = store.read(USER, game.coins)
assert(held ~= nil and held.balance == 250, "the old data is there")
assert(#world.failures == 0, table.concat(world.failures, "\n"))
--- end

return true
