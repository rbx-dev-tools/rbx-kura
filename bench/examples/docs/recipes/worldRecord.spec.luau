local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local worldLibrary = require("../worldLibrary")
local worldRecord = require("./worldRecord")

local WORLD_ID = "w-1234"

local listRegions = function(data: { name: string, regions: { string } }, regions: { string })
    return { name = data.name, regions = regions }, nil
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "a server with no player holds the world, and an offline world's slice reads in one request",
        function(expect)
            local world = Testing.createMemoryWorld()
            local a = worldRecord(worldLibrary(world, "server-a"))
            local list = a.settings.operation({ name = "Settings.list", run = listRegions })
            expect.truthy(a.openWorld(WORLD_ID), "loaded by the server alone")
            expect.equal(world.players("server-a").kicks, {})
            expect.truthy(a.worlds.apply(WORLD_ID, list, { "w-1234-r1" }).ok)

            -- The server shuts down: Kura releases the world in BindToClose.
            world.close("server-a")
            expect.equal(a.worlds.state(WORLD_ID), "None")
            local b = worldRecord(worldLibrary(world, "server-b"))
            expect.equal(b.regionsOf(WORLD_ID), { "w-1234-r1" }, "an offline world's slice, from one read")
            expect.truthy(b.openWorld(WORLD_ID), "the next server takes it")
            local taken = b.worlds.read(WORLD_ID, b.settings)
            expect.equal(if taken ~= nil then taken.regions else nil, { "w-1234-r1" })
            expect.equal(world.failures, {})
        end
    )

    spec.test("what a world holds of value lives in its record: a crash keeps the last save", function(expect)
        local world = Testing.createMemoryWorld()
        local a = worldRecord(worldLibrary(world, "server-a"))
        expect.truthy(a.openWorld(WORLD_ID))
        expect.truthy(a.worlds.apply(WORLD_ID, a.putInChest, "item-1").ok)
        expect.equal(a.worlds.saveAsync(WORLD_ID), "Saved")
        -- An item put in after that save, then the server crashes before the next one.
        expect.truthy(a.worlds.apply(WORLD_ID, a.putInChest, "item-2").ok)
        world.stop("server-a")

        local b = worldRecord(worldLibrary(world, "server-b"))
        local opened: { value: boolean? } = {}
        world.server("server-c").tasks.spawn(function()
            opened.value = b.openWorld(WORLD_ID)
        end)
        world.advance(60)
        expect.equal(opened.value, true, "the next server takes the world once the crashed hold ran out")
        local held = b.worlds.read(WORLD_ID, b.chest)
        expect.equal(
            if held ~= nil then held.items else nil,
            { ["item-1"] = true },
            "the chest as last saved: the item put in after it is undone, never copied"
        )
        expect.equal(world.failures, {})
    end)
end
