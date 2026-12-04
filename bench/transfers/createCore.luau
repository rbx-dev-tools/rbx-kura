-- The core of the library on one simulated server, with what a test game and a spec ask of it by
-- name: an instance made by `createStore` over the bench's fake data stores, their latency,
-- their read cache and their injected faults. Nothing here is a protocol: every member is a call
-- of the public API or of the plug-in host.
--
-- The test game keeps its slices and operations with their types erased, as the records it reads
-- back are: a slice is declared with `unknown` as its type and each operation narrows what it is
-- given.
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createNodeServices = require("./createNodeServices")
local createStore = require("../../src/core/store/createStore")
local hostOf = require("../../src/core/store/hostOf")

type Id = KuraTypes.Id
type Session = KuraTypes.Session

local function createCore(
    server: WorldTypes.Server,
    world: WorldTypes.World,
    storeName: string?,
    -- The write window of another instance of the same server, which this one shares as two
    -- instances of a live server do (`serverShareOf`): their writes, and the count of loads that
    -- numbers their session ids.
    writes: ServiceTypes.WriteWindow?,
    -- True for an instance that reads its request budget (`TransferTypes.NodeOptions`).
    budget: boolean?,
    -- The renewal period of the instance (option `renewSeconds`), the default when nil.
    renewSeconds: number?
): (TransferTypes.Core, KuraTypes.Store)
    local counters: { [string]: number } = {}
    local warnings: { string } = {}
    local services = createNodeServices(server, world, counters, warnings, budget)
    -- Kept when no window is given: the one a budget gives, shared by every instance of the server.
    if writes ~= nil then
        services.writes = writes
    end
    local store = createStore({
        services = services,
        storeName = storeName or TransferFormat.GAME,
        freezeValues = true,
        strictUpdates = true,
        renewSeconds = renewSeconds,
    })
    local host = hostOf(store)
    local slices: { [string]: KuraTypes.Slice<unknown> } = {}

    -- What the servers went through, for the summary of a sweep.
    store.signals.saved.connect(function(_: Id, outcome: KuraTypes.SaveOutcome, _: number)
        if outcome ~= "Saved" then
            services.report.count("core.save." .. outcome, 1)
        end
    end)
    store.signals.sessionLost.connect(function(_: Id)
        services.report.count("core.sessionLost", 1)
    end)

    local function apply(id: Id, operation: string, args: unknown): KuraTypes.Moved
        local session = host.sessionOf(host.recordOf(id))
        if session == nil then
            return {
                ok = false,
                reason = "NotLoaded",
                value = nil,
                deltas = {},
                uniquesIn = {},
                uniquesOut = {},
                balances = {},
            }
        end
        return host.apply(session, operation, args, nil, "game")
    end

    local core: TransferTypes.Core = {
        host = host,
        services = services,
        counters = counters,
        warnings = warnings,
        slice = function(definition: TransferTypes.SliceDefinition)
            local handle = store.slice({
                key = definition.key,
                default = definition.default,
                valuables = definition.valuables,
            })
            slices[definition.key] = handle
        end,
        operation = function(definition: TransferTypes.OperationDefinition): KuraTypes.Operation<unknown, unknown>
            local slice = slices[definition.slice]
            if slice == nil then
                error(`the operation "{definition.name}" names a slice that is not declared`, 0)
            end
            return slice.operation({ name = definition.name, run = definition.run })
        end,
        load = function(id: Id): Session?
            local started = services.clocks.clock()
            local result = store.loadAsync(id)
            if services.clocks.clock() - started >= TransferFormat.LOAD_WAITED_SECONDS then
                services.report.count("core.loadWaited", 1)
            end
            return if result.ok then result.value else nil
        end,
        collect = function(slice: string, collect: (id: Id, data: unknown) -> unknown)
            local handle = slices[slice]
            if handle == nil then
                error(`the collector names the slice "{slice}", which is not declared`, 0)
            end
            handle.beforeSave(collect)
        end,
        loadQuiet = function(id: Id): (Session?, string?)
            local result = store.loadAsync(id, nil, "quiet")
            if result.ok then
                return result.value, nil
            end
            return nil, result.reason
        end,
        release = function(session: Session): KuraTypes.SaveOutcome
            return store.releaseAsync(session)
        end,
        save = host.saveAsync,
        read = function(id: Id, slice: string): unknown
            local handle = slices[slice]
            return if handle ~= nil then store.read(id, handle) else nil
        end,
        apply = apply,
        canMoveValue = store.canMoveValue,
    }
    return core, store
end

return createCore
