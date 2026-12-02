-- The `export type` declarations of a Luau source, in their order (`ApiTypes.Declaration`). A
-- declaration starts at a line `export type` and goes on while the lines are indented, blank, or
-- close a bracket at the start of the line, the layout stylua writes. Pure.
local ApiTypes = require("./ApiTypes")
local normalizeType = require("./normalizeType")

local function parseTypes(source: string): { ApiTypes.Declaration }
    local declarations: { ApiTypes.Declaration } = {}
    local current: { string }? = nil
    local name, params = "", ""
    local function finish()
        if current ~= nil then
            table.insert(
                declarations,
                { name = name, params = params, body = normalizeType(table.concat(current, "\n")) }
            )
            current = nil
        end
    end
    for _, line in string.split(source, "\n") do
        local found, generic, rest = string.match(line, "^export type ([%w_]+)%s*(<?[^=]*>?)%s*=%s*(.*)$")
        if found ~= nil and generic ~= nil and rest ~= nil then
            finish()
            name, params, current = found, normalizeType(generic), { rest }
        elseif current ~= nil and (line == "" or string.match(line, "^[%s})%]|&]") ~= nil) then
            table.insert(current, line)
        else
            finish()
        end
    end
    finish()
    return declarations
end

return parseTypes
