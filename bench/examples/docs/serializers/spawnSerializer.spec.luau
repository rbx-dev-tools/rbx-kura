local SpecTypes = require("../../../spec/SpecTypes")
local asTable = require("../../../../src/libraries/asTable")
local openStore = require("../openStore")
local spawnSerializer = require("./spawnSerializer")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the game holds a Vector3, the key holds numbers, a new server gets the Vector3 back", function(expect)
        local opened = openStore()
        local spawn = spawnSerializer(opened.store, roblox.Vector3)
        expect.truthy(opened.store.loadAsync(USER).ok)
        spawn.update(USER, function()
            return { position = roblox.Vector3.new(10, 5, 2) }
        end)
        local session = opened.store.sessionOf(USER)
        expect.equal(if session then opened.store.releaseAsync(session) else nil, "Saved")
        local record = opened.stored(USER)
        expect.equal(record.data, { spawn = { x = 10, y = 5, z = 2 } }, "the stored form the page shows")
        expect.equal(
            (asTable(record.meta) or {} :: { [unknown]: unknown }).serializers,
            { spawn = 1 },
            "the meta field the page shows"
        )

        local again = openStore(opened.world, "server-b")
        local spawnAgain = spawnSerializer(again.store, roblox.Vector3)
        expect.truthy(again.store.loadAsync(USER).ok)
        local read = again.store.read(USER, spawnAgain)
        expect.truthy(read ~= nil and read.position == roblox.Vector3.new(10, 5, 2), "the Vector3 comes back")
    end)

    spec.test("a damaged stored spawn refuses the load", function(expect)
        local opened = openStore()
        spawnSerializer(opened.store, roblox.Vector3)
        local name = opened.store.nameOf(USER)
        opened.world.put(name.store, name.key, {
            format = 2,
            data = { spawn = { x = "ten" } },
            meta = { serializers = { spawn = 1 } },
        })
        local loaded = opened.store.loadAsync(USER)
        expect.equal(loaded.ok, false)
        if not loaded.ok then
            expect.equal(loaded.reason, "Corrupt")
        end
    end)
end
