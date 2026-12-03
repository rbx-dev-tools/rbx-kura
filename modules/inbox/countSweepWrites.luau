-- The services the sweep deposits through (`sweepOutboxAsync`): the ones it was given, with every
-- write counted against the window of the server as it leaves (requirement E3, review m145,
-- point 4). The sweep runs outside any instance, so no host counts for it: it counts in the window
-- the services carry (`services.writes`, one per engine on Roblox), by the second the write left
-- in, as the core's budget does (`createBudget`, `spend`). Services with no window count nothing:
-- no instance on them reads one. The plug-in surface carries no helper for it, and its 1.0
-- snapshot is frozen: keep this in step with `spend` and `countWrites` in the core.
local Kura = require("./roblox_packages/Kura")

local function countSweepWrites(services: Kura.Services): Kura.Services
    local window = services.writes
    if window == nil then
        return services
    end
    local sent = window.sent
    local function spend()
        local second = math.floor(services.clocks.clock())
        sent[second] = (sent[second] or 0) + 1
    end
    local dataStores = table.clone(services.dataStores)
    dataStores.get = function(name: string): Kura.DataStore
        local store = services.dataStores.get(name)
        local remove = store.RemoveAsync
        return {
            UpdateAsync = function(_, key: string, transform: Kura.Transform): (unknown, Kura.KeyInfo?)
                spend()
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                spend()
                return store:SetAsync(key, value)
            end,
            RemoveAsync = if remove ~= nil
                then function(_, key: string): (unknown, Kura.KeyInfo?)
                    spend()
                    return remove(store, key)
                end
                else nil,
        }
    end
    local counted = table.clone(services)
    counted.dataStores = dataStores
    return counted
end

return countSweepWrites
