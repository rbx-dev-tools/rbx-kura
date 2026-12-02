-- What the checks need of a `pesde.toml`: its `name`, the `lib` of its target and the dependencies
-- on other members of the workspace. A reader of the few lines the workspace writes, not of TOML.
local PackageTypes = require("./PackageTypes")

local function readManifest(text: string): PackageTypes.Manifest
    local manifest: PackageTypes.Manifest = { name = "", lib = nil, dependencies = {} }
    local section = ""
    for _, line in string.split(text, "\n") do
        local header = string.match(line, "^%[([%w_%.]+)%]")
        if header ~= nil then
            section = header
        elseif section == "" and string.match(line, "^name%s*=") then
            manifest.name = string.match(line, '"([^"]+)"') or ""
        elseif section == "target" and string.match(line, "^lib%s*=") then
            manifest.lib = string.match(line, '"([^"]+)"')
        elseif section == "dependencies" then
            local alias, workspace = string.match(line, '^([%w_]+)%s*=%s*{%s*workspace%s*=%s*"([^"]+)"')
            if alias ~= nil and workspace ~= nil then
                table.insert(manifest.dependencies, { alias = alias, workspace = workspace })
            end
        end
    end
    return manifest
end

return readManifest
