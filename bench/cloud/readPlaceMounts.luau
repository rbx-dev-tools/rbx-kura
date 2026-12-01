-- What a rojo project puts in the place it builds: each `$path` of its tree, with the instance it
-- becomes ("ServerStorage.bench.fakes" for the folder `bench/fakes`), and the suffixes of the files
-- its `globIgnorePaths` leave out (".spec.luau" for "**/*.spec.luau", the one form this reads).
-- Raises on a text that is not a project.
local CloudTypes = require("./CloudTypes")
local asTable = require("../../src/libraries/asTable")
local decodeJson = require("./decodeJson")

local function readPlaceMounts(projectText: string): CloudTypes.PlaceMounts
    local project = decodeJson(projectText)
    local tree = asTable(project and project.tree)
    if project == nil or tree == nil then
        error("the project has no tree", 0)
    end
    local place: CloudTypes.PlaceMounts = { mounts = {}, ignoredSuffixes = {} }
    local function walk(node: { [unknown]: unknown }, instance: string)
        local path = node["$path"]
        if type(path) == "string" and instance ~= "" then
            table.insert(place.mounts, { instance = instance, path = path })
        end
        for name, child in node do
            local fields = asTable(child)
            if type(name) == "string" and string.sub(name, 1, 1) ~= "$" and fields ~= nil then
                walk(fields, if instance == "" then name else `{instance}.{name}`)
            end
        end
    end
    walk(tree, "")
    local ignored: { [unknown]: unknown } = asTable(project.globIgnorePaths) or {}
    for _, glob in ignored do
        local suffix = if type(glob) == "string" then string.match(glob, "^%*%*/%*(.+)$") else nil
        if suffix ~= nil then
            table.insert(place.ignoredSuffixes, suffix)
        end
    end
    return place
end

return readPlaceMounts
