local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local moveToWallet = require("./moveToWallet")
local playBuild = require("../playBuild")
local secondStep = require("./secondStep")

local OLDEST = 1234567890
local RECENT = 1234567891
local NEWCOMER = 1234567892

type OldInventory = { gold: number, items: { string } }
type SetInventory = { coins: number, items: { [string]: boolean } }

return function(spec: SpecTypes.Spec)
    spec.test("the coins move from the inventory to the wallet, none lost", function(expect)
        local world = Testing.createMemoryWorld()
        local first = playBuild(world, "a", OLDEST, function(store: Kura.Store)
            return store.slice<<OldInventory>>({ key = "inventory", default = { gold = 0, items = {} } })
        end)
        first.handles.update(OLDEST, function(_: OldInventory): OldInventory?
            return { gold = 3, items = { "shield" } }
        end)
        first.leave()
        local second = playBuild(world, "b", RECENT, secondStep)
        second.handles.update(RECENT, function(_: SetInventory): SetInventory?
            return { coins = 40, items = { sword = true } }
        end)
        second.leave()

        local third = playBuild(world, "c", OLDEST, moveToWallet)
        local slices = third.handles
        expect.equal(third.store.read(OLDEST, slices.inventory), { items = { shield = true } })
        expect.equal(third.store.read(OLDEST, slices.wallet), { coins = 3 })
        expect.truthy(third.store.loadAsync(RECENT).ok)
        expect.equal(third.store.read(RECENT, slices.inventory), { items = { sword = true } })
        expect.equal(third.store.read(RECENT, slices.wallet), { coins = 40 })
        expect.truthy(third.store.loadAsync(NEWCOMER).ok)
        expect.equal(third.store.read(NEWCOMER, slices.wallet), { coins = 0 })
        expect.equal(world.failures, {})
    end)
end
