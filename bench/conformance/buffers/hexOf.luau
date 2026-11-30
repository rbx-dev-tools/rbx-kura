-- The first `count` bytes of a string in hexadecimal, for a note.
local function hexOf(text: string, count: number): string
    local parts: { string } = {}
    for index = 1, math.min(count, #text) do
        parts[index] = string.format("%02x", string.byte(text, index))
    end
    return table.concat(parts)
end

return hexOf
