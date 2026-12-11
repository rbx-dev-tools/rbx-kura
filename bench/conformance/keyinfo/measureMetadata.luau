-- The size of metadata in characters and in UTF-8 bytes, keys and values together (every value a
-- string, as the cases write them).
local function measureMetadata(metadata: { [string]: unknown }): (number, number)
    local characters, bytes = 0, 0
    for key, value in metadata do
        local text = tostring(value)
        characters += (utf8.len(key) or #key) + (utf8.len(text) or #text)
        bytes += #key + #text
    end
    return characters, bytes
end

return measureMetadata
