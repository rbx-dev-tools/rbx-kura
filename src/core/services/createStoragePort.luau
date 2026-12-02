-- The data store port of one instance, over the storage it chooses once, when it is made
-- (requirement A18, design 29.2). The choice never changes afterwards, so a record is never read
-- from one storage and written to the other.
--
--   "roblox"           Roblox's data stores, with no request.
--   "auto", not Studio  the same: on a live server or in the test world a refused call is an
--                       outage (P5), never a reason to serve memory.
--   "auto", in Studio   one probing read (`chooseStorage`), started at once in a thread of its
--                       own so that making the instance never yields. Every call of the port waits
--                       for its answer: the probe comes before any load.
--   "memory"            memory stores, announced; on a live server it raises.
--   "readOnly"          the real records, read once each from Roblox and never written there
--                       (`createReadOnlyStores`), announced; on a live server it raises.
--
-- Before the probe answers, `get` hands out a store that waits for the choice: in a place that
-- was never published, `GetDataStore` itself raises, so no store of Roblox is asked for until the
-- probe has run.
local ControlTypes = require("../control/ControlTypes")
local NamingTypes = require("../naming/NamingTypes")
local ServiceTypes = require("./ServiceTypes")
local announceStorage = require("./announceStorage")
local chooseStorage = require("./chooseStorage")
local createGate = require("../../libraries/createGate")
local createMemoryStores = require("./createMemoryStores")
local createReadOnlyStores = require("./createReadOnlyStores")

type DataStores = ServiceTypes.DataStores

-- The memory stores of the server: made by the first instance that needs them, then shared.
local function memoryStoresOf(services: ServiceTypes.Services): DataStores
    local known = services.memoryStores
    if known ~= nil then
        return known
    end
    local made = createMemoryStores(services.clocks.time)
    services.memoryStores = made
    return made
end

local function fixed(dataStores: DataStores, choice: ServiceTypes.StorageChoice): ServiceTypes.StoragePort
    return {
        dataStores = dataStores,
        state = function(): ServiceTypes.StorageState
            return choice
        end,
    }
end

local function createStoragePort(
    services: ServiceTypes.Services,
    option: ControlTypes.StorageOption,
    environment: ControlTypes.Environment,
    probe: NamingTypes.Name
): ServiceTypes.StoragePort
    if option == "memory" then
        if environment == "live" then
            error(`storage = "memory" is refused on a live server: its data would be lost at every stop (A18)`, 0)
        end
        announceStorage(services, `storage = "memory"`, "memory")
        return fixed(memoryStoresOf(services), "memory")
    elseif option == "readOnly" then
        if environment == "live" then
            error(
                `storage = "readOnly" is refused on a live server: every change of its players would be lost (A18)`,
                0
            )
        end
        announceStorage(services, `storage = "readOnly"`, "readOnly")
        return fixed(createReadOnlyStores(services.dataStores, services.clocks.time), "readOnly")
    elseif option == "roblox" or environment ~= "studio" then
        return fixed(services.dataStores, "roblox")
    end

    local gate = createGate<<ServiceTypes.StorageChoice>>(services.tasks.resume)
    local chosen: DataStores? = nil
    local function current(): DataStores
        if chosen == nil then
            gate.await()
        end
        local picked = chosen
        if picked == nil then
            error("the storage of the instance was not chosen", 0)
        end
        return picked
    end

    services.tasks.spawn(function()
        local choice: ServiceTypes.StorageChoice, cause: string? = chooseStorage(services, probe)
        local memory = choice == "memory"
        chosen = if memory then memoryStoresOf(services) else services.dataStores
        gate.open(choice)
        if memory then
            announceStorage(services, cause or "Studio has no access to the data stores", "memory")
        end
    end)

    local dataStores: DataStores = {
        get = function(name: string): ServiceTypes.DataStore
            local picked = chosen
            if picked ~= nil then
                return picked.get(name)
            end
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    return current().get(name):UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return current().get(name):SetAsync(key, value)
                end,
                RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                    local store = current().get(name)
                    local remove = store.RemoveAsync
                    if remove == nil then
                        error("the data store port has no RemoveAsync", 0)
                    end
                    return remove(store, key)
                end,
            }
        end,
        getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            return current().getFresh(name, key)
        end,
    }
    return {
        dataStores = dataStores,
        state = function(): ServiceTypes.StorageState
            return gate.peek() or "probing"
        end,
    }
end

return createStoragePort
