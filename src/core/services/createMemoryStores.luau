-- The data store port of the core over tables (requirement A18, design 29.2): what an instance
-- uses in Studio when Studio has no access to Roblox's data stores. It keeps what a record needs
-- from a data store, the compare-and-set of `UpdateAsync` (a transform that returns nil writes
-- nothing), the user ids and the metadata a write sets, and the key info stamped by the injected
-- clock. Nothing else: no cache, no budget, no throttle, no fault. The memory world of `testing/`
-- keeps its own fake, with the faults; the main entry never loads it.
--
-- Every value is copied in and out, as a data store keeps text and not the table it was given.
-- The stores last as long as the instance that made them: nothing is kept across servers.
local ServiceTypes = require("./ServiceTypes")
local deepCopy = require("../../libraries/deepCopy")

type Entry = {
    value: unknown,
    version: number,
    created: number,
    updated: number,
    userIds: { number },
    metadata: { [string]: unknown },
}

local function createMemoryStores(clock: () -> number): ServiceTypes.DataStores
    local entries: { [string]: Entry } = {}
    local stores: { [string]: ServiceTypes.DataStore } = {}

    local function infoOf(entry: Entry): ServiceTypes.KeyInfo
        return {
            Version = tostring(entry.version),
            CreatedTime = entry.created,
            UpdatedTime = entry.updated,
            GetUserIds = function(_): { number }
                return table.clone(entry.userIds)
            end,
            GetMetadata = function(_): { [string]: unknown }
                return table.clone(entry.metadata)
            end,
        }
    end

    local function write(path: string, value: unknown, userIds: { number }?, metadata: { [string]: unknown }?): Entry
        local millis = math.floor(clock() * 1000)
        local entry = entries[path]
        if entry == nil then
            local fresh: Entry =
                { value = nil, version = 0, created = millis, updated = millis, userIds = {}, metadata = {} }
            entry = fresh
            entries[path] = entry
        end
        entry.value = deepCopy(value)
        entry.version += 1
        entry.updated = millis
        entry.userIds = if userIds ~= nil then table.clone(userIds) else {}
        entry.metadata = if metadata ~= nil then table.clone(metadata) else {}
        return entry
    end

    local function get(name: string): ServiceTypes.DataStore
        local known = stores[name]
        if known ~= nil then
            return known
        end
        local store: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                local path = name .. "/" .. key
                local entry = entries[path]
                local value, userIds, metadata = transform(
                    if entry ~= nil then deepCopy(entry.value) else nil,
                    if entry ~= nil then infoOf(entry) else nil
                )
                if value == nil then
                    return nil, nil
                end
                local written = write(path, value, userIds, metadata)
                return deepCopy(written.value), infoOf(written)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                return tostring(write(name .. "/" .. key, value, nil, nil).version)
            end,
            RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                local path = name .. "/" .. key
                local entry = entries[path]
                entries[path] = nil
                if entry == nil then
                    return nil, nil
                end
                return deepCopy(entry.value), infoOf(entry)
            end,
        }
        stores[name] = store
        return store
    end

    return {
        get = get,
        getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            local entry = entries[name .. "/" .. key]
            if entry == nil then
                return nil, nil
            end
            return deepCopy(entry.value), infoOf(entry)
        end,
    }
end

return createMemoryStores
