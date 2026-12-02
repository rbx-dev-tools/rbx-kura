local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createVisits = require("./visits")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the zone is saved with the record and read again on another server", function(expect)
        local world = Testing.createMemoryWorld()
        for visit, jobId in { "a", "b", "c" } do
            local store = Kura.createStore({ services = world.server(jobId), storeName = "docs" })
            store.slice({ key = "coins", default = { balance = 0 } })
            local visits = createVisits(store)
            expect.equal(visits.count(USER), 0, "nothing held yet")
            local loaded = store.loadAsync(USER)
            expect.truthy(loaded.ok)
            expect.equal(visits.count(USER), visit, `visit {visit}`)
            if loaded.ok then
                expect.equal(store.releaseAsync(loaded.value), "Saved")
            end
        end
        expect.equal(world.failures, {})
    end)

    spec.test("a server without the module carries the zone unchanged", function(expect)
        local world = Testing.createMemoryWorld()
        local function visit(jobId: string, withModule: boolean): number?
            local store = Kura.createStore({ services = world.server(jobId), storeName = "docs" })
            store.slice({ key = "coins", default = { balance = 0 } })
            local visits = if withModule then createVisits(store) else nil
            local loaded = store.loadAsync(USER)
            local count = if visits then visits.count(USER) else nil
            if loaded.ok then
                store.releaseAsync(loaded.value)
            end
            return count
        end
        expect.equal(visit("a", true), 1)
        expect.equal(visit("b", false), nil)
        expect.equal(visit("c", true), 2)
        expect.equal(world.failures, {})
    end)
end
