-- Lists the marks of a fixture, in order, each at its position in the clean text (every mark taken
-- out, every word kept). Pure.
local CompletionFormat = require("./CompletionFormat")
local CompletionTypes = require("./CompletionTypes")

local function findMarkers(source: string): { CompletionTypes.Marker }
    local markers: { CompletionTypes.Marker } = {}
    local seen: { [string]: boolean } = {}
    for index, line in string.split(source, "\n") do
        local removed = 0
        local from = 1
        while true do
            local first, last, name, equals = string.find(line, CompletionFormat.MARKER_PATTERN, from)
            if first == nil or last == nil or name == nil then
                break
            end
            if seen[name] then
                error(`the mark "{name}" is used twice`, 0)
            end
            seen[name] = true
            local character = first - 1 - removed
            -- The type asked is the one of the name just before the mark, or before its dot: the
            -- last character of that name.
            local hover: CompletionTypes.Position? = nil
            local previous = string.sub(line, first - 1, first - 1)
            if previous == "." and string.match(string.sub(line, first - 2, first - 2), "[%w_]") then
                hover = { line = index - 1, character = character - 2 }
            elseif string.match(previous, "[%w_]") then
                hover = { line = index - 1, character = character - 1 }
            end
            local kind: "complete" | "variant" = if equals == "=" then "variant" else "complete"
            local marker: CompletionTypes.Marker = {
                name = name,
                kind = kind,
                position = { line = index - 1, character = character },
                hover = hover,
            }
            table.insert(markers, marker)
            removed += last - first + 1
            from = last + 1
        end
    end
    return markers
end

return findMarkers
