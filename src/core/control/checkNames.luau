-- Refuses a declaration that names an option it cannot take (requirement C2): a typo, or an
-- option set at a scope where it means nothing. A name that is neither a field of the
-- declaration nor an option of that scope raises, with the names that scope knows, so a typo
-- never keeps a default silently.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local asTable = require("../../libraries/asTable")
local takesScope = require("./takesScope")

local function checkNames(scope: ControlTypes.Scope, declaration: unknown, label: string)
    local fields = asTable(declaration)
    if fields == nil then
        error(`{label} must be a table`, 0)
    end
    local known = ControlFormat.FIELDS[scope]
    for name in fields do
        local option = if type(name) == "string" then ControlFormat.OPTIONS[name] else nil
        local allowed = type(name) == "string"
            and (known[name] == true or (option ~= nil and takesScope(option, scope)))
        if not allowed then
            local names: { string } = {}
            for field in known do
                table.insert(names, field)
            end
            for optionName, other in ControlFormat.OPTIONS do
                if takesScope(other, scope) then
                    table.insert(names, optionName)
                end
            end
            table.sort(names)
            local why = if option ~= nil
                then `"{tostring(name)}" cannot be set per {scope}`
                else `"{tostring(name)}" is not an option`
            error(`{label}: {why}; known here: {table.concat(names, ", ")}`, 0)
        end
    end
end

return checkNames
