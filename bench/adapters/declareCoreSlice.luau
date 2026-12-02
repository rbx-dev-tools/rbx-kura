-- Declares the game's one slice on an instance of the core, with the validation and the migrations
-- of the build the server runs (design 12, the `boot` options), so the core validates and migrates
-- a record inside the load (capability `schema`): a record it refuses is never held. Each migration
-- `<name>` of the build is one step of the slice's list, labelled `<name>`: it runs the operation
-- `migration.<name>` of `gameOperations` on a copy of the slice, and its output is checked by the
-- game's validation before the next step runs (S5).
--
-- The migration `renameGame` is a move instead (S6): the build declares the slice under
-- `SLICE_KEY` as retired, with the steps before the rename, and keeps the game's data under
-- `RENAMED_SLICE_KEY`, whose first step moves the stored slice there, marked as a profile
-- `renameGame` ran on, with the coins and the items counted before and after. The steps after the
-- rename are steps of the new slice.
--
-- A migration whose operation `migrationDown.<name>` exists declares it as its way back (S3), and
-- the slice declares the first `build.serializers` entries of `coreSerializers` (S4), so a build can write
-- the pair of versions of an older one with `rollout = "twoStep"` (design 30.5).
local CoreAdapterFormat = require("./CoreAdapterFormat")
local GameTypes = require("../game/GameTypes")
local KuraTypes = require("../../src/KuraTypes")
local asTable = require("../../src/libraries/asTable")
local coreSerializers = require("./coreSerializers")
local createTemplate = require("../game/createTemplate")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")
local validateGameData = require("../game/validateGameData")

type Slices = { [string]: unknown }

-- A total of the game's slice, wherever the record keeps it, before or after the rename.
local function counted(measure: (data: GameTypes.GameData) -> number): (slices: Slices) -> number
    return function(slices: Slices): number
        local total = 0
        for _, key in { CoreAdapterFormat.SLICE_KEY, CoreAdapterFormat.RENAMED_SLICE_KEY } do
            local data = readGameData(slices[key])
            total += if data then measure(data) else 0
        end
        return total
    end
end

local function itemCount(data: GameTypes.GameData): number
    local items = 0
    for _ in data.items do
        items += 1
    end
    return items
end

-- Moves the stored slice as it is, unknown fields included (S1), marked as migrated. A record that
-- holds no game slice gives nothing, and the new slice starts from its default.
local function renameGame(_: unknown, sources: Slices): unknown
    local source = sources[CoreAdapterFormat.SLICE_KEY]
    if source == nil then
        return nil
    end
    local moved = asTable(source)
    local stamps = if moved then asTable(moved.migrations) else nil
    local rev = if moved then moved.rev else nil
    if moved == nil or stamps == nil or type(rev) ~= "number" then
        error("the game's slice is not the game's data", 0)
    end
    stamps[CoreAdapterFormat.RENAME_MIGRATION] = true
    moved.rev = rev + 1
    return moved
end

-- The operation `kind.<name>` of the game run on a copy of the value, as a step function.
local function runOn(kind: string, name: string): ((value: unknown) -> unknown)?
    local operation = gameOperations[`{kind}.{name}`]
    if operation == nil then
        return nil
    end
    return function(value: unknown): unknown
        local copy = readGameData(value)
        if copy == nil or not operation(copy, {}) then
            error(`the {kind} {name} cannot run on this value`, 0)
        end
        return copy
    end
end

-- The coins a player holds: what the adapter with its modules declares as a valuable.
local function coinsOf(data: GameTypes.GameData): number
    return data.coins
end

local function step(name: string): KuraTypes.Migration
    return {
        label = name,
        up = runOn("migration", name) or function(): unknown
            return error(`the migration {name} does not exist`, 0)
        end,
        down = runOn("migrationDown", name),
        validate = validateGameData,
    }
end

local function declareCoreSlice(
    store: KuraTypes.Store,
    build: GameTypes.Build,
    withValuables: boolean
): KuraTypes.Slice<GameTypes.GameData>
    local migrations: { KuraTypes.Migration } = {}
    local renames = false
    for _, name in build.migrations do
        if name ~= CoreAdapterFormat.RENAME_MIGRATION then
            table.insert(migrations, step(name))
            continue
        end
        renames = true
        store.retiredSlice({ key = CoreAdapterFormat.SLICE_KEY, migrations = migrations })
        local rename: KuraTypes.Migration = {
            label = name,
            reads = { [CoreAdapterFormat.SLICE_KEY] = "retired" },
            move = renameGame,
            validate = validateGameData,
            totals = {
                coins = counted(function(data: GameTypes.GameData): number
                    return data.coins
                end),
                items = counted(itemCount),
            },
        }
        migrations = { rename }
    end
    -- The first `build.serializers` entries of the serializer list (S4), none when 0: the slice as it is.
    local serializers: { KuraTypes.AnySerializer } = {}
    for version = 1, build.serializers do
        table.insert(serializers, coreSerializers[version])
    end
    local default = createTemplate()
    return store.slice({
        key = if renames then CoreAdapterFormat.RENAMED_SLICE_KEY else CoreAdapterFormat.SLICE_KEY,
        default = default,
        validate = function(value: unknown): boolean
            -- A broken validation that refused the default too would stop every server at boot,
            -- where the core checks the default, and would never ship: it refuses every record.
            if build.brokenValidate and value ~= default then
                return false
            end
            return validateGameData(value)
        end,
        migrations = migrations,
        serializer = if #serializers > 0 then serializers else nil,
        -- The coins, on every server of the adapter with its modules (`startCoreModules`).
        valuables = if withValuables then { coins = coinsOf } else nil,
    })
end

return declareCoreSlice
