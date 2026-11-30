-- Narrows the stored value of a world chest the game wrote by hand, or nil when it is not one.
local GameTypes = require("../game/GameTypes")
local asTable = require("../../src/libraries/asTable")
local readGameData = require("../game/readGameData")

local function readChest(value: unknown): GameTypes.ChestData?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    -- The chest has the shape of two fields of a profile, so the same reader narrows it.
    local read = readGameData({ deposits = fields.deposits, items = fields.items })
    return if read then { deposits = read.deposits, items = read.items } else nil
end

return readChest
