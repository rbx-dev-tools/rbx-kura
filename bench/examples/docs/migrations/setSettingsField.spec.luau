local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local playBuild = require("../playBuild")
local setSettingsField = require("./setSettingsField")

local USER = 1234567890

type OldProfile = { title: string, settings: { music: boolean, sfx: boolean? } }

return function(spec: SpecTypes.Spec)
    spec.test("a step that sets the field loads a player saved before it", function(expect)
        local world = Testing.createMemoryWorld()
        local before = playBuild(world, "a", USER, function(store: Kura.Store)
            return store.slice<<OldProfile>>({ key = "profile", default = { title = "", settings = { music = true } } })
        end)
        before.handles.update(USER, function(_: OldProfile): OldProfile?
            return { title = "Builder", settings = { music = false } }
        end)
        before.leave()

        local after = playBuild(world, "b", USER, setSettingsField)
        expect.equal(
            after.store.read(USER, after.handles),
            { title = "Builder", settings = { music = false, sfx = true } }
        )
        expect.equal(world.failures, {})
        expect.equal(world.warnings, {})
    end)
end
