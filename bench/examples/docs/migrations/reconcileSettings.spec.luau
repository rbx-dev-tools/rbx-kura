local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local playBuild = require("../playBuild")
local reconcileSettings = require("./reconcileSettings")

local USER = 1234567890

type OldProfile = { title: string, settings: { music: boolean, volume: number } }

return function(spec: SpecTypes.Spec)
    spec.test("with reconcile, a field added inside settings reaches a player saved before it", function(expect)
        local world = Testing.createMemoryWorld()
        local before = playBuild(world, "a", USER, function(store: Kura.Store)
            return store.slice<<OldProfile>>({
                key = "profile",
                default = { title = "", settings = { music = true, volume = 1 } },
            })
        end)
        before.handles.update(USER, function(_: OldProfile): OldProfile?
            return { title = "Builder", settings = { music = false, volume = 0.5 } }
        end)
        before.leave()

        local after = playBuild(world, "b", USER, reconcileSettings)
        expect.equal(
            after.store.read(USER, after.handles),
            { title = "Builder", settings = { music = false, volume = 0.5, sfx = true } }
        )
        expect.equal(world.failures, {})
        expect.equal(world.warnings, {})
    end)
end
