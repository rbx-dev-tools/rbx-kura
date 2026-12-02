local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local playBuild = require("../playBuild")
local renameField = require("./renameField")
local secondStep = require("./secondStep")

local OLDEST = 1234567890
local RECENT = 1234567891

type OldInventory = { gold: number, items: { string } }
type RenamedInventory = { coins: number, items: { string } }

return function(spec: SpecTypes.Spec)
    spec.test("a record runs only the steps above its version", function(expect)
        local world = Testing.createMemoryWorld()
        -- Saved by the build before any step: version 0.
        local first = playBuild(world, "a", OLDEST, function(store: Kura.Store)
            return store.slice<<OldInventory>>({ key = "inventory", default = { gold = 0, items = {} } })
        end)
        first.handles.update(OLDEST, function(_: OldInventory): OldInventory?
            return { gold = 2, items = { "shield" } }
        end)
        first.leave()
        -- Saved by the build with step 1: version 1.
        local second = playBuild(world, "b", RECENT, renameField)
        second.handles.update(RECENT, function(_: RenamedInventory): RenamedInventory?
            return { coins = 9, items = { "sword" } }
        end)
        second.leave()

        local third = playBuild(world, "c", OLDEST, secondStep)
        expect.equal(third.store.read(OLDEST, third.handles), { coins = 2, items = { shield = true } })
        expect.truthy(third.store.loadAsync(RECENT).ok)
        expect.equal(third.store.read(RECENT, third.handles), { coins = 9, items = { sword = true } })
        expect.equal(world.failures, {})
    end)
end
