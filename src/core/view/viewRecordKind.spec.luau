-- The view of a slot (requirements A17 and N7): it decodes the slices the kind of the record
-- holds, as the load of that record does, and no other slice is filled from its default.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createRecordsGame = require("../../testing/createRecordsGame")

local PLAYER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a view of a slot holds the slices of a slot, and none of the profile", function(expect)
        local world = createMemoryWorld()
        local holder = createRecordsGame(world, "job-a")
        local slot = holder.slot(PLAYER, "1")
        expect.truthy(holder.playerData.loadAsync(PLAYER).ok)
        expect.truthy(holder.playerData.createRecordAsync(slot).ok)
        expect.truthy(holder.build.update(slot, function(data)
            return { blocks = data.blocks + 3 }
        end).ok)
        expect.equal(holder.playerData.saveAsync(slot), "Saved")

        local viewer = createRecordsGame(world, "job-b")
        local viewed = viewer.playerData.viewAsync(slot)
        expect.truthy(viewed.ok, "the view answers")
        if viewed.ok then
            expect.truthy(viewed.value.exists)
            expect.truthy(viewed.value.held, "the slot is held on the other server")
            expect.equal(viewed.value.read(viewer.build), { blocks = 3 })
            expect.equal(viewed.value.read(viewer.coins), nil, "a slot holds no coins")
            expect.equal(viewed.value.read(viewer.plot), nil, "nor a plot")
        end
    end)
end
