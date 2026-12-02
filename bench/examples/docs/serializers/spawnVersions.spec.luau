local SpecTypes = require("../../../spec/SpecTypes")
local asTable = require("../../../../src/libraries/asTable")
local openStore = require("../openStore")
local spawnVersions = require("./spawnVersions")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a record entry 1 wrote loads with it and is saved again with entry 2", function(expect)
        local first = openStore()
        local spawn = spawnVersions(first.store, roblox.Vector3, 1)
        expect.truthy(first.store.loadAsync(USER).ok)
        spawn.update(USER, function()
            return { position = roblox.Vector3.new(10, 5, 2) }
        end)
        local session = first.store.sessionOf(USER)
        expect.equal(if session then first.store.releaseAsync(session) else nil, "Saved")
        local before = first.stored(USER)
        expect.equal(before.data, { spawn = { x = 10, y = 5, z = 2 } })
        expect.equal((asTable(before.meta) or {} :: { [unknown]: unknown }).serializers, { spawn = 1 })

        local second = openStore(first.world, "server-b")
        local spawnAgain = spawnVersions(second.store, roblox.Vector3)
        expect.truthy(second.store.loadAsync(USER).ok)
        local read = second.store.read(USER, spawnAgain)
        expect.truthy(read ~= nil and read.position == roblox.Vector3.new(10, 5, 2), "the Vector3 comes back")
        expect.equal(second.store.saveAsync(USER), "Saved")
        local after = second.stored(USER)
        expect.equal(after.data, { spawn = { 10, 5, 2 } })
        expect.equal((asTable(after.meta) or {} :: { [unknown]: unknown }).serializers, { spawn = 2 })
        expect.equal(first.world.failures, {})
    end)
end
