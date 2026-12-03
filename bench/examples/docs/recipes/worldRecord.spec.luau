local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local worldLibrary = require("../worldLibrary")
local worldRecord = require("./worldRecord")

local WORLD_ID = "w-1234"

-- The two services the recipe asks the engine for: a GUID maker, and the plain data store the
-- regions go to, whose keys the spec reads.
local function createGame(guid: string, regions: { [string]: buffer })
    local services: { [string]: unknown } = {
        HttpService = {
            GenerateGUID = function(_: unknown, _: boolean): string
                return guid
            end,
        },
        DataStoreService = {
            GetDataStore = function(_: unknown, _: string)
                return {
                    SetAsync = function(_: unknown, key: string, bytes: buffer)
                        regions[key] = bytes
                    end,
                }
            end,
        },
    }
    return {
        GetService = function(_: unknown, name: string): unknown
            return services[name]
        end,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a server with no player holds the world, writes the bytes first, and reads it back", function(expect)
        local world = Testing.createMemoryWorld()
        local regions: { [string]: buffer } = {}
        local a =
            worldRecord(worldLibrary(world, "server-a"), createGame("1a2b3c4d-0000-4000-8000-000000000001", regions))
        expect.truthy(a.openWorld(WORLD_ID), "loaded by the server alone")
        expect.equal(world.players("server-a").kicks, {})
        local held = a.worlds.read(WORLD_ID, a.terrain)
        expect.equal(if held ~= nil then held.hold else nil, "1a2b3c4d", "the token of this hold")

        expect.truthy(a.saveRegion(WORLD_ID, "r1", buffer.fromstring("terrain bytes")))
        local key = "w-1234/r1/1a2b3c4d"
        expect.equal(buffer.tostring(regions[key]), "terrain bytes", "the bytes are in their plain key")
        expect.equal(a.regionsOf(WORLD_ID), { r1 = key }, "and the record points at them")
        expect.equal(a.saveRegion("w-9999", "r1", buffer.create(1)), false, "a world not held here")

        -- The server shuts down: Kura releases the world in BindToClose.
        world.close("server-a")
        expect.equal(a.worlds.state(WORLD_ID), "None")
        local b =
            worldRecord(worldLibrary(world, "server-b"), createGame("5e6f7a8b-0000-4000-8000-000000000002", regions))
        expect.equal(b.regionsOf(WORLD_ID), { r1 = key }, "an offline world's slice, from one read")
        expect.truthy(b.openWorld(WORLD_ID), "the next server takes it")
        local taken = b.worlds.read(WORLD_ID, b.terrain)
        expect.equal(if taken ~= nil then taken.hold else nil, "5e6f7a8b", "with a token of its own")
        expect.equal(if taken ~= nil then taken.regions else nil, { r1 = key })
        expect.equal(world.failures, {})
    end)

    spec.test("what a world holds of value lives in its record: a crash keeps the last save", function(expect)
        local world = Testing.createMemoryWorld()
        local regions: { [string]: buffer } = {}
        local a =
            worldRecord(worldLibrary(world, "server-a"), createGame("1a2b3c4d-0000-4000-8000-000000000001", regions))
        expect.truthy(a.openWorld(WORLD_ID))
        expect.truthy(a.worlds.apply(WORLD_ID, a.putInChest, "item-1").ok)
        expect.truthy(a.saveRegion(WORLD_ID, "r1", buffer.fromstring("terrain bytes")))
        expect.equal(a.worlds.saveAsync(WORLD_ID), "Saved")
        -- An item put in after that save, then the server crashes before the next one.
        expect.truthy(a.worlds.apply(WORLD_ID, a.putInChest, "item-2").ok)
        world.stop("server-a")
        for name, bytes in regions do
            expect.equal(string.find(buffer.tostring(bytes), "item", 1, true), nil, `{name} carries no item`)
        end

        local b =
            worldRecord(worldLibrary(world, "server-b"), createGame("5e6f7a8b-0000-4000-8000-000000000002", regions))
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
