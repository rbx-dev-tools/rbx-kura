-- The data store port of `storage = "readOnly"` (design 35.3): the real records, read from
-- Roblox's data stores, and never a write there. The first call on a key reads it once with
-- `getFresh` and puts what it found into memory stores of this instance, released (`releasedCopy`):
-- a live server that holds the record is neither asked for it nor waited for. Every call after
-- that, the core's writes included (the lease, the saves, the release), goes to the memory stores
-- only, so changes last as long as the server and are dropped when it stops. Listing versions and
-- reading one are reads, and go to Roblox.
--
-- Yields on the first call of a key, as a read of Roblox does; a read that fails raises, as an
-- outage does, and the next call reads again.
local ServiceTypes = require("./ServiceTypes")
local createMemoryStores = require("./createMemoryStores")
local releasedCopy = require("../record/releasedCopy")

local function createReadOnlyStores(real: ServiceTypes.DataStores, clock: () -> number): ServiceTypes.DataStores
    local memory = createMemoryStores(clock)
    -- The keys read from Roblox, by "<store>/<key>".
    local seeded: { [string]: boolean } = {}

    local function seed(name: string, key: string)
        local path = name .. "/" .. key
        if seeded[path] then
            return
        end
        local value = real.getFresh(name, key)
        -- Another call may have read the key while this one waited: the first answer stays.
        if seeded[path] then
            return
        end
        seeded[path] = true
        if value ~= nil then
            memory.get(name):SetAsync(key, releasedCopy(value))
        end
    end

    local stores: { [string]: ServiceTypes.DataStore } = {}
    local function get(name: string): ServiceTypes.DataStore
        local known = stores[name]
        if known ~= nil then
            return known
        end
        local inner = memory.get(name)
        local store: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                seed(name, key)
                return inner:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                seeded[name .. "/" .. key] = true
                return inner:SetAsync(key, value)
            end,
            RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                seed(name, key)
                local remove = inner.RemoveAsync
                if remove == nil then
                    error("the memory stores have no RemoveAsync", 0)
                end
                return remove(inner, key)
            end,
        }
        stores[name] = store
        return store
    end

    return {
        get = get,
        getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            seed(name, key)
            return memory.getFresh(name, key)
        end,
        listVersions = real.listVersions,
        versionAt = real.versionAt,
    }
end

return createReadOnlyStores
