-- A buffer of the bytes given, in order, for specs: `bufferOf(0, 255, 61)`.
local function bufferOf(...: number): buffer
    local values = { ... }
    local made = buffer.create(#values)
    for index, value in values do
        buffer.writeu8(made, index - 1, value)
    end
    return made
end

return bufferOf
