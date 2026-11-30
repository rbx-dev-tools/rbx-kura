-- Declares the game's one slice on an instance of the core, with the validation and the migrations
-- of the build the server runs (design 12, the `boot` options), so the core validates and migrates
-- a record inside the load (capability `schema`): a record it refuses is never held. A migration
-- `<name>` runs the operation `migration.<name>` of `gameOperations` on a copy of the slice, and its
-- output is checked by the game's validation before the next step runs (S5).
--
-- The migration `renameGame` is a record migration instead (S6): the build keeps the slice under
-- `RENAMED_SLICE_KEY`, and the record migration moves the stored slice there, marked as a
-- profile `renameGame` ran on, with the coins and the items counted before and after.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local asTable = require("../../src/libraries/asTable")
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

-- Moves the stored slice as it is, unknown fields included (S1), marked as migrated.
local function renameGame(slices: Slices): Slices
    local moved = asTable(slices[CoreAdapterFormat.SLICE_KEY])
    local stamps = if moved then asTable(moved.migrations) else nil
    local rev = if moved then moved.rev else nil
    if moved == nil or stamps == nil or type(rev) ~= "number" then
        error("the game's slice is not the game's data", 0)
    end
    stamps[CoreAdapterFormat.RENAME_MIGRATION] = true
    moved.rev = rev + 1
    return { [CoreAdapterFormat.RENAMED_SLICE_KEY] = moved }
end

local function declareCoreSlice(
    playerData: PlayerDataTypes.PlayerData,
    build: GameTypes.Build
): PlayerDataTypes.Slice<GameTypes.GameData>
    local migrations: { PlayerDataTypes.Migration } = {}
    local renames = false
    for _, name in build.migrations do
        if name == CoreAdapterFormat.RENAME_MIGRATION then
            renames = true
            continue
        end
        local operation = gameOperations[`migration.{name}`]
        table.insert(migrations, {
            name = name,
            up = function(old: unknown): unknown
                local copy = readGameData(old)
                if copy == nil or operation == nil or not operation(copy, {}) then
                    error(`the migration {name} cannot run on this value`, 0)
                end
                return copy
            end,
            validate = validateGameData,
        })
    end
    local default = createTemplate()
    local slice = playerData.slice({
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
    })
    if renames then
        playerData.recordMigration({
            name = CoreAdapterFormat.RENAME_MIGRATION,
            reads = { CoreAdapterFormat.SLICE_KEY },
            writes = { CoreAdapterFormat.RENAMED_SLICE_KEY },
            up = renameGame,
            totals = {
                coins = counted(function(data: GameTypes.GameData): number
                    return data.coins
                end),
                items = counted(itemCount),
            },
        })
    end
    return slice
end

return declareCoreSlice
