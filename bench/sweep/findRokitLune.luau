-- The Lune binary rokit installed for the version a `rokit.toml` names, under the rokit folder
-- `root`, or nil when it is not there. The `lune` on the path of a rokit install is a shim that
-- starts this binary: killing the shim leaves the binary running with the shim's output open, so a
-- sweep starts the binary itself. Rokit keeps a tool at
-- `<root>/tool-storage/<author>/<name>/<version>/<name>[.exe]`.
local fs = require("@lune/fs")

local function findRokitLune(root: string, manifest: string, windows: boolean): string?
    local author, name, version = string.match("\n" .. manifest, '\n%s*lune%s*=%s*"([%w_%-]+)/([%w_%-]+)@([^"]+)"')
    if author == nil or name == nil or version == nil then
        return nil
    end
    local extension = if windows then ".exe" else ""
    for _, owner in { author, string.lower(author) } do
        local path = `{root}/tool-storage/{owner}/{name}/{version}/{name}{extension}`
        if fs.isFile(path) then
            return path
        end
    end
    return nil
end

return findRokitLune
