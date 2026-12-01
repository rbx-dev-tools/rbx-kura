-- The examples of the user documentation: "<group>/<name>" for every `.luau` file of a folder
-- below `DocsFormat.FOLDER`, specs and `*Types.luau` left out, in a stable order.
local DocsFormat = require("./DocsFormat")
local fs = require("@lune/fs")

local function listFixtures(): { string }
    local names: { string } = {}
    for _, group in fs.readDir(DocsFormat.FOLDER) do
        local folder = `{DocsFormat.FOLDER}/{group}`
        if not fs.isDir(folder) then
            continue
        end
        for _, file in fs.readDir(folder) do
            local name = string.match(file, "^([%w_]+)%.luau$")
            if name ~= nil and string.match(name, "Types$") == nil then
                table.insert(names, `{group}/{name}`)
            end
        end
    end
    table.sort(names)
    return names
end

return listFixtures
