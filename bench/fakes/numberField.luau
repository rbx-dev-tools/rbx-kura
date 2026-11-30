-- The number a value of unknown shape holds under `name`, or `default` when it holds none.
local asTable = require("../../src/libraries/asTable")

local function numberField(value: unknown, name: string, default: number): number
    local fields = asTable(value)
    local held = if fields then fields[name] else nil
    return if typeof(held) == "number" then held else default
end

return numberField
