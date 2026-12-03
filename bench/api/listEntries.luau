-- The public entries of the repository: the core (`src/init.luau`, named `Kura`) and the entry of
-- each module (`modules/<name>/init.luau`, named by its folder), in a stable order.
local ApiTypes = require("./ApiTypes")
local fs = require("@lune/fs")

local function listEntries(): { ApiTypes.Entry }
    local entries: { ApiTypes.Entry } = { { name = "Kura", path = "src/init.luau" } }
    local folders = fs.readDir("modules")
    table.sort(folders)
    for _, folder in folders do
        local path = `modules/{folder}/init.luau`
        if fs.isFile(path) then
            table.insert(entries, { name = folder, path = path })
        end
    end
    return entries
end

return listEntries
