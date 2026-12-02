-- The text of a link file, the way pesde writes one: the module the link names, and every type
-- its entry exports again, with the parameters and their defaults (measured on pesde 0.7.6,
-- docs/requirements.md section 0), so `Kura.Store` reads the same through the link.
local PackageFormat = require("./PackageFormat")

local function linkText(requirePath: string, entryText: string): string
    local lines = { PackageFormat.LINK_HEADER, `local module = require("{requirePath}")` }
    for _, line in string.split(entryText, "\n") do
        local name, params = string.match(line, "^export type ([%w_]+)(%b<>)%s*=")
        if name == nil then
            name = string.match(line, "^export type ([%w_]+)%s*=")
            params = ""
        end
        if name ~= nil and params ~= nil then
            local args = ""
            if params ~= "" then
                local names = {}
                for param in string.gmatch(string.sub(params, 2, -2), "[^,]+") do
                    table.insert(names, string.match(param, "^%s*([%w_%.]+)") or "")
                end
                args = `<{table.concat(names, ", ")}>`
            end
            table.insert(lines, `export type {name}{params} = module.{name}{args}`)
        end
    end
    table.insert(lines, "return module")
    table.insert(lines, "")
    return table.concat(lines, "\n")
end

return linkText
