-- Declares every operation of `gameOperations` as a named operation of the core, on the game's
-- slice, under the same name. The operations of the test game change a table in place; the core
-- keeps immutable values, so each runs on a copy that the core adopts when the operation agrees.
local CoreAdapterTypes = require("./CoreAdapterTypes")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")

type CoreOperations = CoreAdapterTypes.CoreOperations

local function declareCoreOperations(
    playerData: PlayerDataTypes.PlayerData,
    slice: PlayerDataTypes.Slice<GameTypes.GameData>
): CoreOperations
    local declared: CoreOperations = {}
    for name, operation in gameOperations do
        declared[name] = playerData.operation({
            name = name,
            slice = slice,
            run = function(data: GameTypes.GameData, args: GameTypes.OperationArgs): (GameTypes.GameData?, boolean)
                -- The reader builds every table anew: a copy no other value shares.
                local copy = readGameData(data)
                if copy == nil or not operation(copy, args) then
                    return nil, false
                end
                return copy, true
            end,
        })
    end
    return declared
end

return declareCoreOperations
