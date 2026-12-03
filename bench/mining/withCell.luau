-- A region's bytes with one cell set to a block id (4 bytes a cell, little endian).
local function withCell(blocks: string, cell: number, id: number): string
    local at = cell * 4
    local bytes = string.char(id % 256, (id // 256) % 256, (id // 65536) % 256, id // 16777216)
    return string.sub(blocks, 1, at) .. bytes .. string.sub(blocks, at + 5)
end

return withCell
