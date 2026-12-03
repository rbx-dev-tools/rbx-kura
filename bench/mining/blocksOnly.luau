-- A set of block items as a slice of items holds them (`MiningTypes.Items`), with no tool.
local MiningTypes = require("./MiningTypes")

local function blocksOnly(blocks: { [string]: boolean }): MiningTypes.Items
    local tools: { [string]: boolean } = {}
    return { blocks = blocks, tools = tools }
end

return blocksOnly
