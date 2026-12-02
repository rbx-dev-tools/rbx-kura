local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local robloxSinks = require("./robloxSinks")

return function(spec: SpecTypes.Spec)
    spec.test("the logger is handed to the services the instance runs on", function(expect)
        local world = Testing.createMemoryWorld()
        local given: { [string]: unknown } = {}
        local library = table.clone(Kura)
        library.createRobloxServices = function(options: Kura.RobloxOptions?): Kura.Services
            given.log = if options then options.log else nil
            return world.server("server-a")
        end
        local function logger(_: Kura.LogEvent) end
        local store = robloxSinks(library, logger)
        expect.equal(given.log, logger)
        expect.equal(store.storage(), "roblox")
        expect.equal(world.failures, {})
    end)
end
