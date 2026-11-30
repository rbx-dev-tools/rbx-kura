-- One version of a fixture's text: every mark taken out, and the mark named `target` applied, with
-- the variant named `with` applied too when given. A completion mark takes out the word after it,
-- and the `= value,` that follows when that word starts a field, so luau-lsp sees what a developer
-- has typed so far. A variant replaces the rest of its line. With no target, the clean text. Pure.
local CompletionFormat = require("./CompletionFormat")
local CompletionTypes = require("./CompletionTypes")

local function placeMarker(source: string, target: string?, with: string?): CompletionTypes.Placed
    local lines = string.split(source, "\n")
    local position: CompletionTypes.Position? = nil
    local applied = 0
    for index, line in lines do
        local from = 1
        while true do
            local first, last, name, equals, text = string.find(line, CompletionFormat.MARKER_PATTERN, from)
            if first == nil or last == nil or name == nil then
                break
            end
            local before, after = string.sub(line, 1, first - 1), string.sub(line, last + 1)
            if name == target then
                position = { line = index - 1, character = first - 1 }
            end
            if (name == target or name == with) and equals == "=" then
                line = before .. (text or "")
                applied += 1
                break
            elseif name == target or name == with then
                local rest = string.gsub(after, "^%w*", "", 1)
                if string.match(rest, "^%s*=") then
                    rest = string.gsub(rest, "^%s*=[^,]*,", "", 1)
                end
                line = before .. rest
                applied += 1
            else
                line = before .. after
            end
            from = first
        end
        lines[index] = line
    end
    if target ~= nil and position == nil then
        error(`no mark is named "{target}"`, 0)
    elseif with ~= nil and applied < 2 then
        error(`no mark is named "{with}", or it shares a line after "{target}"`, 0)
    end
    return { text = table.concat(lines, "\n"), position = position or { line = 0, character = 0 } }
end

return placeMarker
