-- Replaces what lies between two marker lines of a document with `body`, keeping the markers, so
-- the report can be written into docs/immutability.md again and again. Gives nil when a marker is
-- missing.
local function fillSection(document: string, begin: string, finish: string, body: string): string?
    local first = string.find(document, begin, 1, true)
    if first == nil then
        return nil
    end
    local afterBegin = first + #begin
    local last = string.find(document, finish, afterBegin, true)
    if last == nil then
        return nil
    end
    return string.sub(document, 1, afterBegin - 1) .. "\n\n" .. body .. "\n\n" .. string.sub(document, last)
end

return fillSection
