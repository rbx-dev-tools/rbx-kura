-- Requirement N3 and N7: every store name an instance derives is checked at `createStore` with its
-- longest form, the store of a player's own records with the longest tester and user id
-- included, so a name too long fails there with the name and the option to shorten, never at the
-- first quarantine or the first slot. Short chosen names let a long `storeName` fit.
local Kura = require("../..")
local NamingTypes = require("./NamingTypes")
local RecordsTypes = require("../records/RecordsTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")

type Extra = {
    storeNames: NamingTypes.StoreNames?,
    kinds: RecordsTypes.KindsConfig?,
    testers: { [number]: NamingTypes.Override }?,
}

local function create(storeName: string, extra: Extra?): Kura.Store
    local world = Testing.createMemoryWorld()
    local given: Extra = extra or {}
    return Kura.createStore({
        services = world.server("server-a"),
        storeName = storeName,
        storeNames = given.storeNames,
        kinds = given.kinds,
        testers = given.testers,
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("a derived name too long fails at createStore, naming it and the option", function(expect)
        local long = string.rep("g", 45)
        local message = expect.fails(function()
            create(long, { storeNames = { quarantine = "q" } })
        end, "the world store of 45 characters passes 50")
        expect.truthy(string.find(message, `"{long}.world"`, 1, true) ~= nil, message)
        expect.truthy(string.find(message, "storeNames.world", 1, true) ~= nil, message)
        expect.truthy(string.find(message, "quarantine", 1, true) == nil, "the chosen quarantine fits")
        local names: NamingTypes.StoreNames = { world = "g-w", quarantine = "g-q" }
        create(long, { storeNames = names })
    end)

    spec.test("every name too long is listed at once", function(expect)
        local message = expect.fails(function()
            create(string.rep("g", 45))
        end)
        expect.truthy(string.find(message, "storeNames.world", 1, true) ~= nil, message)
        expect.truthy(string.find(message, "storeNames.quarantine", 1, true) ~= nil, message)
    end)

    spec.test("the own store is checked with the longest tester and user id", function(expect)
        local name = string.rep("g", 30)
        local kinds: RecordsTypes.KindsConfig = { slot = { maxSlots = 2 } }
        -- 30 + ".own" + ".u999999999999" is 48: it fits without a tester.
        create(name, { kinds = kinds })
        -- With the tester ".tqa-long" it is 57: refused here, where it once failed at the first slot.
        local message = expect.fails(function()
            create(name, { kinds = kinds, testers = { [1234567890] = { tester = "qa-long" } } })
        end)
        expect.truthy(string.find(message, `{name}.own.tqa-long.u999999999999`, 1, true) ~= nil, message)
        expect.truthy(string.find(message, "storeNames.own", 1, true) ~= nil, message)
        create(
            name,
            { kinds = kinds, testers = { [1234567890] = { tester = "qa-long" } }, storeNames = { own = "g-o" } }
        )
        -- Without kinds there is no own store to check.
        create(string.rep("g", 39), { testers = { [1234567890] = { tester = "qa-long" } } })
    end)
end
