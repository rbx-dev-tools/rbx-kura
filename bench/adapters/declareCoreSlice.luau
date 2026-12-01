-- Declares the game's one slice on an instance of the core, with the validation and the migrations
-- of the build the server runs (design 12, the `boot` options), so the core validates and migrates
-- a record inside the load (capability `schema`): a record it refuses is never held. Each migration
-- `<name>` of the build is one step of the slice's list, labelled `<name>`: it runs the operation
-- `migration.<name>` of `gameOperations` on a copy of the slice, and its output is checked by the
-- game's validation before the next step runs (S5).
--
-- The migration `renameGame` is a plain step too, which marks the profile as the other libraries
-- do: the move of the slice to another key waits for the moves between slices (design 30.10, part
-- 2), when the scenario `sliceRenamedDuringRollout` moves it again.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createTemplate = require("../game/createTemplate")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")
local validateGameData = require("../game/validateGameData")

local function declareCoreSlice(
    playerData: PlayerDataTypes.PlayerData,
    build: GameTypes.Build
): PlayerDataTypes.Slice<GameTypes.GameData>
    local migrations: { PlayerDataTypes.Migration } = {}
    for _, name in build.migrations do
        local operation = gameOperations[`migration.{name}`]
        table.insert(migrations, {
            label = name,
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
    return playerData.slice({
        key = CoreAdapterFormat.SLICE_KEY,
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
end

return declareCoreSlice
