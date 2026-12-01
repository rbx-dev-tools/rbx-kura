-- Validation of the stored form at every write (requirement I6, C4, design 20.4): in Studio and in
-- the test world a codec that writes a form the service refuses is caught at the edit that caused
-- it; on a live server the edit passes and the save refuses to send it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890

type Level = { depth: number }

-- An instance whose slice stores `depth` as that many nested tables: a codec with a bug once the
-- depth passes what a stored form may hold.
local function instance(
    world: TestingTypes.MemoryWorld,
    studio: boolean,
    option: boolean?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Level>)
    local services = world.server("job-a")
    services.server.isStudio = studio
    -- Left unmarked when not Studio: a live server, where the option is taken as set (C4).
    services.server.testWorld = nil
    local playerData = createPlayerData(
        services,
        { game = "spec", dataVersion = 1, environment = "test", validateEveryWrite = option }
    )
    local start: Level = { depth = 1 }
    local slice = playerData.slice({
        key = "level",
        default = start,
        codec = {
            encode = function(value: Level): unknown
                local stored: unknown = true
                for _ = 1, value.depth do
                    stored = { inner = stored }
                end
                return stored
            end,
            decode = function(_stored: unknown): Level
                return { depth = 1 }
            end,
        },
    })
    return playerData, slice
end

local function deeper(): Level
    return { depth = SliceFormat.MAX_DEPTH + 1 }
end

return function(spec: SpecTypes.Spec)
    spec.test("in Studio a codec that writes a refused form is caught at the edit", function(expect)
        local world = createMemoryWorld()
        local playerData, slice = instance(world, true, nil)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        local result = playerData.update(USER_ID, slice, deeper)
        expect.equal(result.ok, false)
        if not result.ok then
            expect.equal(result.reason, "Invalid")
            expect.truthy(string.find(tostring(result.detail), "nested deeper than", 1, true) ~= nil)
        end
        expect.equal(playerData.read(USER_ID, slice), { depth = 1 }, "the slice is unchanged")
    end)

    spec.test("turning it off in Studio is ignored, with a warning", function(expect)
        local world = createMemoryWorld()
        local playerData, slice = instance(world, true, false)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.update(USER_ID, slice, deeper).ok, false)
        local warned = false
        for _, message in world.warnings do
            warned = warned
                or string.find(message, "the option validateEveryWrite = false is ignored in studio", 1, true)
                    ~= nil
        end
        expect.truthy(warned)
    end)

    spec.test("in production the edit passes, and the save refuses to send the refused form", function(expect)
        local world = createMemoryWorld()
        local playerData, slice = instance(world, false, nil)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.update(USER_ID, slice, deeper).ok, true)
        expect.equal(playerData.saveAsync(USER_ID), "Failed")
        local warned = false
        for _, message in world.warnings do
            warned = warned or string.find(message, 'slice "level" has a stored form', 1, true) ~= nil
        end
        expect.truthy(warned, "the save says which slice and why")
    end)

    spec.test("the option turns it on in production", function(expect)
        local world = createMemoryWorld()
        local playerData, slice = instance(world, false, true)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.update(USER_ID, slice, deeper).ok, false)
    end)
end
