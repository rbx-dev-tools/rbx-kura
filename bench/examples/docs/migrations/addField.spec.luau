local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local addField = require("./addField")
local playBuild = require("../playBuild")

local USER = 1234567890

type OldCoins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("a field added to the default is filled in for a player saved before it", function(expect)
        local world = Testing.createMemoryWorld()
        local before = playBuild(world, "a", USER, function(store: Kura.Store)
            return store.slice<<OldCoins>>({ key = "coins", default = { balance = 0 } })
        end)
        before.handles.update(USER, function(_: OldCoins): OldCoins?
            return { balance = 5 }
        end)
        before.leave()

        local after = playBuild(world, "b", USER, addField)
        expect.equal(after.store.read(USER, after.handles), { balance = 5, gems = 0 })
        expect.equal(world.failures, {})
    end)
end
