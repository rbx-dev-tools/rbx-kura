-- The data a save of a build may store for the value `data` in an older pair of versions (S3, design
-- 30.5): with `rollout = "twoStep"`, a save writes the pair switched on, through the way back of each
-- step above it. Walks the build's steps from the last one, applying each way back the test game
-- has (`migrationDown.<name>` of `gameOperations`) on a copy, and stops at the first step without
-- one. The value itself is not in the list. None for a value that is not the game's data.
local GameTypes = require("../game/GameTypes")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")

local function olderPairs(data: unknown, steps: { string }): { GameTypes.GameData }
    local older: { GameTypes.GameData } = {}
    local current = readGameData(data)
    for index = #steps, 1, -1 do
        local down = gameOperations[`migrationDown.{steps[index]}`]
        if current == nil or down == nil then
            break
        end
        local copy = readGameData(current)
        if copy == nil or not down(copy, {}) then
            break
        end
        table.insert(older, copy)
        current = copy
    end
    return older
end

return olderPairs
