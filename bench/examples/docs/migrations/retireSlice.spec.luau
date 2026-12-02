local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local playBuild = require("../playBuild")
local retireSlice = require("./retireSlice")

local USER = 1234567890

type Quests = { done: { string } }

-- The slices the key of the player holds, as stored.
local function storedSlices(world: Testing.MemoryWorld, store: Kura.Store): { [unknown]: unknown }
    local name = store.nameOf(USER)
    local record: { [unknown]: unknown } = asTable(world.stored(name.store, name.key)) or {}
    return asTable(record.data) or {}
end

return function(spec: SpecTypes.Spec)
    spec.test("the data of a retired slice is removed at the next save", function(expect)
        local world = Testing.createMemoryWorld()
        local before = playBuild(world, "a", USER, function(store: Kura.Store)
            return store.slice<<Quests>>({ key = "quests", default = { done = {} } })
        end)
        before.handles.update(USER, function(_: Quests): Quests?
            return { done = { "tutorial" } }
        end)
        before.leave()
        expect.truthy(storedSlices(world, before.store).quests ~= nil, "saved by the old build")

        local after = playBuild(world, "b", USER, function(store: Kura.Store)
            retireSlice(store)
            return true
        end)
        after.leave()
        expect.equal(storedSlices(world, after.store).quests, nil)
        expect.equal(world.failures, {})
    end)
end
