-- Starts an instance of the library on a server of a new memory world, as Studio, the test world
-- or a live server would run it (requirement C4), with the options a spec gives. The clock of
-- `os.clock` is the world's plus `time.now`, which the spec moves by hand to time a copy.
local InstanceTypes = require("./InstanceTypes")
local KuraTypes = require("../../src/KuraTypes")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createStore = require("../../src/core/store/createStore")

local function startInstance(
    environment: InstanceTypes.Environment,
    options: InstanceTypes.Options?
): InstanceTypes.Started
    local world = createMemoryWorld()
    local services = world.server(`job-{environment}`)
    services.server.isStudio = environment == "studio"
    services.server.testWorld = if environment == "test" then true else nil
    local time = { now = 0 }
    local worldClock = services.clocks.clock
    services.clocks.clock = function(): number
        return worldClock() + time.now
    end
    local config: { [string]: unknown } = { services = services, game = "spec", dataVersion = 1 }
    if options ~= nil then
        for name, value in options do
            config[name] = value
        end
    end
    -- The names and values of the options are checked by the instance at run time (C2).
    local store = createStore((config :: unknown) :: KuraTypes.Config)
    return { store = store, world = world, time = time }
end

return startInstance
