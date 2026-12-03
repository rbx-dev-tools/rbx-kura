-- The services of one server with its writes counted: every `UpdateAsync` and `RemoveAsync` made
-- through them, by store name, when it is made (the write may fail; a spec that counts injects
-- no failure). What the specs of the cost of a trade measure with (design 36.9).
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TradeTypes = require("./TradeTypes")

local function countStoreCalls(services: ServiceTypes.Services): (ServiceTypes.Services, TradeTypes.CallCounts)
    local counts: TradeTypes.CallCounts = {}
    local function count(name: string, call: string)
        local calls = counts[name]
        if calls == nil then
            calls = {}
            counts[name] = calls
        end
        calls[call] = (calls[call] or 0) + 1
    end
    local inner = services.dataStores
    local dataStores: ServiceTypes.DataStores = table.clone(inner)
    dataStores.get = function(name: string): ServiceTypes.DataStore
        local store = inner.get(name)
        local remove = store.RemoveAsync
        local counted: ServiceTypes.DataStore = {
            UpdateAsync = function(_: ServiceTypes.DataStore, key: string, transform: ServiceTypes.Transform)
                count(name, "UpdateAsync")
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_: ServiceTypes.DataStore, key: string, value: unknown): string
                count(name, "SetAsync")
                return store:SetAsync(key, value)
            end,
            RemoveAsync = if remove ~= nil
                then function(_: ServiceTypes.DataStore, key: string)
                    count(name, "RemoveAsync")
                    return remove(store, key)
                end
                else nil,
        }
        return counted
    end
    local wrapped: ServiceTypes.Services = table.clone(services)
    wrapped.dataStores = dataStores
    return wrapped, counts
end

return countStoreCalls
