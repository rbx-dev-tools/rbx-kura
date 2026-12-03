-- The data store port a module of an instance writes through (`host.services.dataStores`): the
-- instance's own, with every write counted against the window of the server as it leaves
-- (requirement E3, design 23.4). The inbox deposit, the decisions of a transaction, a support
-- order, the shared pump: a module's writes draw on the same budget as the saves, so they count
-- against the same allowance, and the saves of the server give way to them as to each other
-- (review m145, point 4).
--
-- The core's own writes do not go through it: each counts itself where it is sent (`sendSave`,
-- `acquireRecord`, `quarantineRecord`, the tools), so a write is counted once. Reads are not
-- counted: the window holds writes.
local ServiceTypes = require("../services/ServiceTypes")

local function countWrites(dataStores: ServiceTypes.DataStores, spend: () -> ()): ServiceTypes.DataStores
    local counted: { [string]: ServiceTypes.DataStore } = {}
    local port = table.clone(dataStores)
    port.get = function(name: string): ServiceTypes.DataStore
        local known = counted[name]
        if known ~= nil then
            return known
        end
        local store = dataStores.get(name)
        local remove = store.RemoveAsync
        local made: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                spend()
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                spend()
                return store:SetAsync(key, value)
            end,
            RemoveAsync = if remove ~= nil
                then function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                    spend()
                    return remove(store, key)
                end
                else nil,
        }
        counted[name] = made
        return made
    end
    return port
end

return countWrites
