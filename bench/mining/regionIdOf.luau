-- The id of a region of the world: "w1-r3", the record id of the recipe's layout.
local MiningFormat = require("./MiningFormat")

local function regionIdOf(index: number): string
    return `{MiningFormat.WORLD}-r{index}`
end

return regionIdOf
