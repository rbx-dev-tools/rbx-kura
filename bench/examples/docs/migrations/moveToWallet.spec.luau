local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local moveToWallet = require("./moveToWallet")
local playBuild = require("../playBuild")
local secondStep = require("./secondStep")

local OLDEST = 1234567890
local RECENT = 1234567891
local NEWCOMER = 1234567892

type OldInventory = { gold: number, items: { string } }
type SetInventory = { coins: number, items: { [string]: boolean } }

-- The data and the migration versions of a stored record, as the page shows them.
local function stored(world: Testing.MemoryWorld, name: { store: string, key: string }): unknown
    local record = asTable(world.stored(name.store, name.key))
    local meta = asTable(record and record.meta)
    return { data = record and record.data, versions = meta and meta.versions }
end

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
        local name = second.store.nameOf(RECENT)
        expect.equal(stored(world, name), {
            data = { inventory = { coins = 40, items = { sword = true } } },
            versions = { inventory = 2 },
        }, "the record the page shows before the move")

        local third = playBuild(world, "c", OLDEST, moveToWallet)
        local slices = third.handles
        expect.equal(third.store.read(OLDEST, slices.inventory), { items = { shield = true } })
        expect.equal(third.store.read(OLDEST, slices.wallet), { coins = 3 })
        expect.truthy(third.store.loadAsync(RECENT).ok)
        expect.equal(third.store.read(RECENT, slices.inventory), { items = { sword = true } })
        expect.equal(third.store.read(RECENT, slices.wallet), { coins = 40 })
        expect.truthy(third.store.loadAsync(NEWCOMER).ok)
        expect.equal(third.store.read(NEWCOMER, slices.wallet), { coins = 0 })
        local recent = third.store.sessionOf(RECENT)
        expect.equal(if recent ~= nil then third.store.releaseAsync(recent) else nil, "Saved")
        expect.equal(stored(world, name), {
            data = { inventory = { items = { sword = true } }, wallet = { coins = 40 } },
            versions = { inventory = 3, wallet = 1 },
        }, "the record the page shows after the move")
        expect.equal(world.failures, {})
    end)
end
