-- Every file the entry files load, directly or not, read from the sources: each `require("...")`
-- of a file is followed to the file it names (`resolveRequire`), comments left out. Nothing is
-- run. A relative require that names no file is listed in `missing`, and a require that is not
-- relative in `foreign`, instead of being followed.
local LibraryTypes = require("./LibraryTypes")
local fs = require("@lune/fs")
local resolveRequire = require("./resolveRequire")

local function requireGraph(entries: { string }): LibraryTypes.RequireGraph
    local graph: LibraryTypes.RequireGraph = { files = {}, requiredBy = {}, missing = {}, foreign = {} }
    local function visit(file: string)
        if graph.files[file] then
            return
        end
        graph.files[file] = true
        for _, line in string.split(fs.readFile(file), "\n") do
            local code = string.match(line, "^(.-)%-%-") or line
            for path in string.gmatch(code, 'require%("([^"]+)"%)') do
                local required = resolveRequire(file, path)
                if required == nil then
                    table.insert(graph.foreign, { from = file, path = path })
                elseif fs.isFile(required) then
                    if not graph.files[required] then
                        graph.requiredBy[required] = file
                    end
                    visit(required)
                else
                    table.insert(graph.missing, { from = file, path = path })
                end
            end
        end
    end
    for _, entry in entries do
        visit(entry)
    end
    return graph
end

return requireGraph
