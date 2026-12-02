local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local passCheck = require("./passCheck")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a trial is active and stores nothing; a purchase is owned and kept in meta.passes", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        local bought = false
        -- The two Roblox services the page's check calls.
        local fakeGame = {
            GetService = function(_: any, name: string): any
                if name == "Players" then
                    return {
                        GetPlayerByUserId = function(_: any, userId: number)
                            return { UserId = userId }
                        end,
                    }
                end
                return {
                    GetPassOwnershipAsync = function(_: any, _player: any, _passId: number)
                        return { Owned = bought, Active = true }
                    end,
                }
            end,
        }
        local game = passCheck(store, fakeGame)
        expect.truthy(store.loadAsync(USER).ok)
        expect.equal(game.passes.status(USER, "vip"), "Trial")
        expect.equal(game.isVip(USER), true)
        store.saveAsync(USER)
        local function meta(): { [unknown]: unknown }
            local record: { [unknown]: unknown } = asTable(world.stored("mygame", "u1234567890")) or {}
            return asTable(record.meta) or {}
        end
        expect.equal(meta().passes, nil, "a trial writes nothing")
        bought = true
        game.passes.refreshAsync(USER)
        expect.equal(game.passes.status(USER, "vip"), "Owned")
        store.saveAsync(USER)
        expect.equal(meta().passes, { ["1234567"] = true }, "the page's stored excerpt")
        expect.equal(world.failures, {})
    end)
end
