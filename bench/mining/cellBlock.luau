-- The block id at a cell of a region's bytes (4 bytes a cell, little endian), 0 for air or for a
-- region not generated yet (empty bytes).
local function cellBlock(blocks: string, cell: number): number
    if #blocks < (cell + 1) * 4 then
        return 0
    end
    local a, b, c, d = string.byte(blocks, cell * 4 + 1, cell * 4 + 4)
    return a + b * 256 + c * 65536 + d * 16777216
end

return cellBlock
