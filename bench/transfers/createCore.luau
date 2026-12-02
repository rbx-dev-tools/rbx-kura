-- The core of the library on one simulated server, with what a test game and a spec ask of it by
-- name: an instance made by `createPlayerData` over the bench's fake data stores, their latency,
-- their read cache and their injected faults. Nothing here is a protocol: every member is a call
-- of the public API or of the plug-in host.
--
-- The test game keeps its slices and operations with their types erased, as the records it reads
-- back are: a slice is declared with `unknown` as its type and each operation narrows what it is
-- given.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createNodeServices = require("./createNodeServices")
local createPlayerData = require("../../src/core/store/createPlayerData")

type Id = PlayerDataTypes.Id
type Session = PlayerDataTypes.Session

local function createCore(
    server: WorldTypes.Server,
    world: WorldTypes.World
): (TransferTypes.Core, PlayerDataTypes.PlayerData)
    local counters: { [string]: number } = {}
    local warnings: { string } = {}
    local services = createNodeServices(server, world, counters, warnings)
    local playerData = createPlayerData({
        services = services,
        game = TransferFormat.GAME,
        dataVersion = TransferFormat.DATA_VERSION,
        environment = "test",
        freezeValues = true,
        strictUpdates = true,
    })
    local host = playerData.host
    local slices: { [string]: PlayerDataTypes.Slice<unknown> } = {}

    -- What the servers went through, for the summary of a sweep.
    playerData.signals.saved.connect(function(_: Id, outcome: PlayerDataTypes.SaveOutcome, _: number)
        if outcome ~= "Saved" then
            services.report.count("core.save." .. outcome, 1)
        end
    end)
    playerData.signals.sessionLost.connect(function(_: Id)
        services.report.count("core.sessionLost", 1)
    end)

    local function apply(id: Id, operation: string, args: unknown): PlayerDataTypes.Moved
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
            local handle = playerData.slice({ key = definition.key, default = definition.default })
            local totals: { [string]: (data: unknown) -> number } = definition.totals or {}
            for name, measure in totals do
                handle.total(name, measure)
            end
            if definition.uniques ~= nil then
                handle.uniques(definition.uniques)
            end
            slices[definition.key] = handle
        end,
        operation = function(
            definition: TransferTypes.OperationDefinition
        ): PlayerDataTypes.Operation<unknown, unknown>
            local slice = slices[definition.slice]
            if slice == nil then
                error(`the operation "{definition.name}" names a slice that is not declared`, 0)
            end
            return slice.operation({ name = definition.name, run = definition.run })
        end,
        load = function(id: Id): Session?
            local started = services.clocks.clock()
            local result = playerData.loadAsync(id)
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
            local result = playerData.loadAsync(id, nil, "quiet")
            if result.ok then
                return result.value, nil
            end
            return nil, result.reason
        end,
        release = function(session: Session): PlayerDataTypes.SaveOutcome
            return playerData.releaseAsync(session)
        end,
        save = host.save,
        read = function(id: Id, slice: string): unknown
            local handle = slices[slice]
            return if handle ~= nil then playerData.read(id, handle) else nil
        end,
        apply = apply,
        canMoveValue = playerData.canMoveValue,
    }
    return core, playerData
end

return createCore
