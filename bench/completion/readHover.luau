-- The type a `textDocument/hover` answer shows, on one line: the code block of its markdown, with
-- `local name:` and runs of spaces taken out. Nil when there is no hover. Pure.
local asTable = require("../../src/libraries/asTable")

local function readHover(result: unknown): string?
    local answer = asTable(result)
    local contents = if answer then asTable(answer.contents) else nil
    local value = if contents then contents.value else nil
    if type(value) ~= "string" then
        return nil
    end
    local code = string.match(value, "```luau\n(.-)\n```") or value
    code = string.gsub(code, "%s+", " ")
    code = string.gsub(code, "^local [%w_]+: ", "")
    return code
end

return readHover
