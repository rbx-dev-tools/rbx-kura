local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local playBuild = require("../playBuild")
local renameField = require("./renameField")

local USER = 1234567890
local NEWCOMER = 1234567891

type OldInventory = { gold: number, items: { string } }

return function(spec: SpecTypes.Spec)
    spec.test("a step renames a field once, and a new player starts from the default", function(expect)
        local world = Testing.createMemoryWorld()
        local before = playBuild(world, "a", USER, function(store: Kura.Store)
            return store.slice<<OldInventory>>({ key = "inventory", default = { gold = 0, items = {} } })
        end)
        before.handles.update(USER, function(_: OldInventory): OldInventory?
            return { gold = 7, items = { "sword" } }
        end)
        before.leave()

        local after = playBuild(world, "b", USER, renameField)
        expect.equal(after.store.read(USER, after.handles), { coins = 7, items = { "sword" } })
        after.leave()
        -- Saved at version 1: the step does not run a second time.
        local again = playBuild(world, "c", USER, renameField)
        expect.equal(again.store.read(USER, again.handles), { coins = 7, items = { "sword" } })

        expect.truthy(again.store.loadAsync(NEWCOMER).ok)
        expect.equal(again.store.read(NEWCOMER, again.handles), { coins = 0, items = {} })
        expect.equal(world.failures, {})
    end)
end
