local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local eraseOnRequest = require("./eraseOnRequest")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player is reset by an admin, then erased with every record of theirs", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({
            services = world.server("a"),
            game = "docs",
            dataVersion = 1,
            kinds = { slot = { maxSlots = 2 } },
        })
        local game = declareCoins(playerData)
        playerData.slice({ key = "world", default = { blocks = 0 }, kind = "slot" })
        local loaded = playerData.loadAsync(USER)
        assert(loaded.ok, "loaded")
        playerData.apply(USER, game.earn, 30)
        local slot = playerData.idOf({ kind = "slot", userId = USER, slot = "main" })
        local created = playerData.createRecordAsync(slot)
        assert(created.ok, "a slot")
        expect.equal(eraseOnRequest.resetPlayer(playerData, USER), "Reset (save: Saved).")
        expect.equal(playerData.read(USER, game.coins), { balance = 0 })
        expect.equal(playerData.releaseAsync(loaded.value), "Saved")

        local profile = playerData.nameOf(USER)
        local slotName = playerData.nameOf(slot)
        expect.equal(eraseOnRequest.erasePlayer(playerData, USER), "Erased.")
        expect.equal(world.stored(profile.store, profile.key), nil, "the profile is gone")
        expect.equal(world.stored(slotName.store, slotName.key), nil, "and the slot")
        expect.equal(world.failures, {})
    end)
end
