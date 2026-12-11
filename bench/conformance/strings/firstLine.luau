-- The first line of an error text, cut to 120 characters: what the notes of a conformance case keep
-- of a problem, so a stack trace never fills the report.
local MAX_CHARACTERS = 120

local function firstLine(problem: unknown): string
    local text = tostring(problem)
    return string.sub(string.match(text, "^[^\n]*") or text, 1, MAX_CHARACTERS)
end

return firstLine
