-- A memory world whose servers tell the test of every data store call they make, twice: before
-- the call reaches the store, and once it answered (not when it raised). The test does there what
-- a real server would see happen while the request is away: a player leaves, a release is asked
-- for, another server writes. An error raised by `step` is the error of the call.
--
-- Servers made before the wrap are not watched: wrap the world first, then start the games.
local ServiceTypes = require("../core/services/ServiceTypes")
local TestingTypes = require("./TestingTypes")

local function interceptCalls(world: TestingTypes.MemoryWorld, step: TestingTypes.CallStep): TestingTypes.MemoryWorld
    local wrapped = table.clone(world)
    wrapped.server = function(jobId: string): ServiceTypes.Services
        local services = world.server(jobId)
        local get, getFresh = services.dataStores.get, services.dataStores.getFresh
        services.dataStores.get = function(name: string): ServiceTypes.DataStore
            local store = get(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    step("before", "UpdateAsync", key)
                    local value, info = store:UpdateAsync(key, transform)
                    step("after", "UpdateAsync", key)
                    return value, info
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
            }
        end
        services.dataStores.getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            step("before", "GetAsync", key)
            local value, info = getFresh(name, key)
            step("after", "GetAsync", key)
            return value, info
        end
        return services
    end
    return wrapped
end

return interceptCalls
