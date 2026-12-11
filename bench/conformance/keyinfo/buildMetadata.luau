-- Metadata of `pairs` pairs holding `total` characters in all, keys and values together: the keys
-- are "a", "b", "c", and so on, one character each, and the values are `filler` repeated, as even as
-- the total allows (the first values are one longer).
local function buildMetadata(pairs: number, total: number, filler: string): { [string]: unknown }
    local valueTotal = total - pairs
    local base = valueTotal // pairs
    local extra = valueTotal % pairs
    local metadata: { [string]: unknown } = {}
    for index = 1, pairs do
        metadata[string.char(96 + index)] = string.rep(filler, base + (if index <= extra then 1 else 0))
    end
    return metadata
end

return buildMetadata
