-- Whether the place a rojo project builds holds every module a task script loads, read from the
-- sources, before any run on the real service. A module that loads in Lune, where every file of
-- the repository is there, raises on a Roblox server when the place lacks one file of its graph:
-- the task then ends with "Requested module experienced an error while loading" and nothing of
-- the suite runs (seen on the real service when the fakes took a type from `bench/sim`, a folder
-- the place did not mount).
--
-- The entries are the `require(<Service>.a.b.c)` of the task script, an instance path the project
-- mounts. From them every `require("...")` is followed (`requireGraph`). Returns one line per
-- problem, none when the place loads:
--   an entry no `$path` of the project holds, or that names no file;
--   a relative require that names no file;
--   a file of the graph outside every `$path`, with the file that requires it;
--   a file of the graph the project leaves out (`globIgnorePaths`, the spec files);
--   a require of a library of Lune, which a Roblox server does not have.
local fs = require("@lune/fs")
local readPlaceMounts = require("./readPlaceMounts")
local requireGraph = require("../libraries/requireGraph")

local function checkPlaceRequires(projectText: string, taskSource: string): { string }
    local place = readPlaceMounts(projectText)
    local problems: { string } = {}
    local entries: { string } = {}
    for instance in string.gmatch(taskSource, "require%(([%a_][%w_]*%.[%w_%.]+)%)") do
        local found: string? = nil
        for _, mount in place.mounts do
            local prefix = mount.instance .. "."
            if string.sub(instance, 1, #prefix) == prefix then
                local rest = string.gsub(string.sub(instance, #prefix + 1), "%.", "/")
                local base = `{mount.path}/{rest}`
                found = if fs.isFile(base .. ".luau") then base .. ".luau" else base .. "/init.luau"
            end
        end
        if found == nil then
            table.insert(problems, `the task requires {instance}, which no $path of the project holds`)
        elseif not fs.isFile(found) then
            table.insert(problems, `the task requires {instance}, which names no file ({found})`)
        else
            table.insert(entries, found)
        end
    end

    local graph = requireGraph(entries)
    for _, required in graph.missing do
        table.insert(problems, `{required.from} requires "{required.path}", which names no file`)
    end
    for _, required in graph.foreign do
        table.insert(problems, `{required.from} requires "{required.path}", which a Roblox server does not have`)
    end
    local files: { string } = {}
    for file in graph.files do
        table.insert(files, file)
    end
    table.sort(files)
    for _, file in files do
        local by = graph.requiredBy[file]
        local from = if by ~= nil then `, required by {by}` else ""
        local mounted = false
        for _, mount in place.mounts do
            mounted = mounted or string.sub(file, 1, #mount.path + 1) == mount.path .. "/"
        end
        if not mounted then
            table.insert(problems, `{file} is in no $path of the project{from}`)
        end
        for _, suffix in place.ignoredSuffixes do
            if string.sub(file, -#suffix) == suffix then
                table.insert(problems, `{file} is left out of the place by the project ({suffix}){from}`)
            end
        end
    end
    return problems
end

return checkPlaceRequires
