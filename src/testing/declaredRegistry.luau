-- The slices a game declares, live and retired, in a registry of their own, for the snapshot test
-- and `checkMigrations` (design 30.8). The game's `declare` runs on an instance of the memory
-- world, so every check of a declaration runs as in the game; each slice and retired slice is also
-- declared, in the same order, on a registry these checks own, which a load of their own can seal
-- and step without touching the instance. The instance declares every kind of record (N7): the
-- game's configuration is not known here, and a slice of a kind it lacks fails `checkDeclarations`.
local ControlTypes = require("../core/control/ControlTypes")
local PlayerDataTypes = require("../PlayerDataTypes")
local SliceTypes = require("../core/slices/SliceTypes")
local TestingFormat = require("./TestingFormat")
local createMemoryWorld = require("./createMemoryWorld")
local createPlayerData = require("../core/store/createPlayerData")
local declareRetired = require("../core/slices/declareRetired")
local declareSlice = require("../core/slices/declareSlice")

local function declaredRegistry(
    declare: (playerData: PlayerDataTypes.PlayerData) -> (),
    unknown: { slices: ControlTypes.UnknownKeys?, fields: ControlTypes.UnknownKeys? }?
): SliceTypes.Registry
    local world = createMemoryWorld()
    local playerData = createPlayerData({
        services = world.server(TestingFormat.CHECK_SERVER),
        game = TestingFormat.CHECK_GAME,
        dataVersion = 1,
        kinds = TestingFormat.SNAPSHOT_KINDS,
    })
    local registry: SliceTypes.Registry = {
        slices = {},
        order = {},
        unknownSlices = if unknown ~= nil then unknown.slices else nil,
    }
    local declared = table.clone(playerData)
    declared.slice = function<T>(definition: PlayerDataTypes.SliceDefinition<T>): PlayerDataTypes.Slice<T>
        local handle = playerData.slice(definition)
        -- T is erased for the registry, as `createPlayerData` erases it.
        local erased = table.clone((definition :: unknown) :: SliceTypes.Definition)
        -- The instance's option stands for a slice that sets none (A21).
        if erased.unknownFields == nil and unknown ~= nil then
            erased.unknownFields = unknown.fields
        end
        local entry = declareSlice(registry, erased)
        -- Its totals too: the seal refuses a move with no totals into a slice that declares some.
        local watched = table.clone(handle)
        watched.total = function(name: string, measure: (data: T) -> number)
            handle.total(name, measure)
            entry.totals[name] = (measure :: unknown) :: (data: unknown) -> number -- T erased, as above
        end
        return watched
    end
    declared.retiredSlice = function(definition: PlayerDataTypes.RetiredSliceDefinition)
        playerData.retiredSlice(definition)
        declareRetired(registry, definition, nil)
    end
    declare(declared)
    return registry
end

return declaredRegistry
