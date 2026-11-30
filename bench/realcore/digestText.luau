-- Eight hexadecimal digits that stand for a text: the same text gives the same digits on every
-- server, and the text cannot be read back from them. The events name servers by the digest of
-- their job id, so the judge can tell them apart and no id of a server is printed.
local function digestText(text: string): string
    local hash = 5381
    for index = 1, #text do
        hash = (hash * 33 + string.byte(text, index)) % 4294967296
    end
    return string.format("%08x", hash)
end

return digestText
