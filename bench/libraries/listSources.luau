-- The path of every source file under `directory` (`.luau`, specs excluded), in a stable order,
-- for the specs that read the sources themselves.
local fs = require("@lune/fs")

local function listSources(directory: string): { string }
    local found: { string } = {}
    local function visit(folder: string)
        local entries = fs.readDir(folder)
        table.sort(entries)
        for _, entry in entries do
            local path = `{folder}/{entry}`
            if fs.isDir(path) then
                visit(path)
            elseif string.sub(entry, -5) == ".luau" and string.sub(entry, -10) ~= ".spec.luau" then
                table.insert(found, path)
            end
        end
    end
    visit(directory)
    return found
end

return listSources
