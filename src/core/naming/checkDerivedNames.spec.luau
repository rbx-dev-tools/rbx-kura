-- Requirement N3: every store name an instance derives is checked at `createStore`, so a name too
-- long fails there with the name and the option to shorten, never at the first quarantine. Short chosen names let a long `storeName` fit.
local Kura = require("../..")
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")

type Extra = {
    storeNames: NamingTypes.StoreNames?,
}

local function create(storeName: string, extra: Extra?): Kura.Store
    local world = Testing.createMemoryWorld()
    local given: Extra = extra or {}
    return Kura.createStore({
        services = world.server("server-a"),
        storeName = storeName,
        storeNames = given.storeNames,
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
end
