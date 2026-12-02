-- What a game sees of the saves of a record (requirement A32, design 32.3).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local KEY = "u1234567890"

return function(spec: SpecTypes.Spec)
    spec.test("a change waits for a save, the save clears it and is dated and measured", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        expect.equal(playerData.saveInfo(USER_ID), nil, "no session held")
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        local loaded = playerData.saveInfo(USER_ID)
        expect.equal(if loaded then loaded.dirty else nil, false, "nothing changed yet")
        expect.equal(if loaded then loaded.bytes else 0, nil, "nothing measured before a save")

        playerData.apply(USER_ID, game.earn, 30)
        local changed = playerData.saveInfo(USER_ID)
        expect.equal(if changed then changed.dirty else nil, true)
        expect.truthy(changed ~= nil and table.isfrozen(changed), "read only")

        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        local saved = playerData.saveInfo(USER_ID)
        if saved == nil then
            error("the record is held")
        end
        expect.equal(saved.dirty, false)
        expect.equal(saved.outcome, "Saved")
        expect.equal(saved.savedAt, world.server("job-a").clocks.time())
        expect.truthy((saved.bytes or 0) > 0, "the size of the record as saved")
    end)

    spec.test("a failed save is named, keeps the change waiting and the time of the last that landed", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        local first = playerData.saveInfo(USER_ID)
        local landedAt = if first then first.savedAt else nil
        world.advance(5)
        playerData.apply(USER_ID, game.earn, 30)
        world.failNext("UpdateAsync", KEY, "before")
        local outcome = playerData.saveAsync(USER_ID)
        local info = playerData.saveInfo(USER_ID)
        if info == nil then
            error("the record is held")
        end
        expect.equal(info.outcome, outcome)
        expect.truthy(info.outcome ~= "Saved", "the save did not land")
        expect.equal(info.dirty, true)
        expect.equal(info.savedAt, landedAt)
    end)
end
