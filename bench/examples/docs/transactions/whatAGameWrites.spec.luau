local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local whatAGameWrites = require("./whatAGameWrites")

local SELLER, BUYER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("the trade of the page runs, and is refused at once when no record is held", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        -- The module is created before any record loads, so the page's trade finds none held.
        local trade = whatAGameWrites(store, SELLER, BUYER, "sword-1")
        expect.equal(trade.status(), "failed")
        expect.equal(trade.result(), { ok = false, reason = "NotLoaded", detail = "player/u1234567890" })
        expect.equal(world.failures, {})
    end)
end
