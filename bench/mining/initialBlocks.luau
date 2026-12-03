-- The terrain a region is generated with at its first load, the same on every server: its bytes,
-- and the ids of its blocks. A cell is air or a block whose id is unique in the run (1000 per
-- region), so that mining it gives the item of that id and nothing else has it.
local MiningFormat = require("./MiningFormat")

local function initialBlocks(index: number): (string, { number })
    local parts: { string } = {}
    local ids: { number } = {}
    for cell = 0, MiningFormat.CELLS - 1 do
        -- A fixed pattern: about AIR_SHARE of the cells are air.
        local air = (cell * 7 + index * 3) % 4 == 0
        local id = if air then 0 else index * MiningFormat.BLOCKS_PER_REGION + cell + 1
        if id ~= 0 then
            table.insert(ids, id)
        end
        table.insert(parts, string.char(id % 256, (id // 256) % 256, (id // 65536) % 256, id // 16777216))
    end
    return table.concat(parts), ids
end

return initialBlocks
