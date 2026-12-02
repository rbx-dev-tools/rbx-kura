-- Every golden case of the repository (requirement A35): this version's (`bench/golden/records/`)
-- and each release's (`bench/golden/v<version>/`), read from their JSON files, the name of a case
-- prefixed by its folder. Raises on a file that is not a case, so a broken file is never skipped.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local asTable = require("../../src/libraries/asTable")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local function asCase(decoded: unknown, path: string): GoldenTypes.Case
    local fields = asTable(decoded)
    local keys = if fields ~= nil then asTable(fields.keys) else nil
    local reads = if fields ~= nil then asTable(fields.reads) else nil
    local listed = if fields ~= nil then asTable(fields.listed) else nil
    local members = if fields ~= nil then asTable(fields.members) else nil
    if
        fields == nil
        or type(fields.name) ~= "string"
        or keys == nil
        or reads == nil
        or listed == nil
        or members == nil
    then
        error(`{path} is not a golden case`, 0)
    end
    local case: GoldenTypes.Case = {
        name = path,
        about = if type(fields.about) == "string" then fields.about else "",
        keys = {},
        reads = {},
        listed = {},
        members = {},
    }
    for _, entry in keys do
        local key = asTable(entry)
        if key == nil or type(key.store) ~= "string" or type(key.key) ~= "string" then
            error(`{path} holds a key with no store or no name`, 0)
        end
        table.insert(case.keys, { store = key.store, key = key.key, value = key.value })
    end
    for _, entry in reads do
        local read = asTable(entry)
        if read == nil or type(read.id) ~= "string" or type(read.slice) ~= "string" then
            error(`{path} holds a read with no id or no slice`, 0)
        end
        table.insert(case.reads, { id = read.id, slice = read.slice, value = read.value })
    end
    for _, id in listed do
        table.insert(case.listed, tostring(id))
    end
    for _, userId in members do
        if type(userId) == "number" then
            table.insert(case.members, userId)
        end
    end
    return case
end

local function listGolden(): { GoldenTypes.Case }
    local cases: { GoldenTypes.Case } = {}
    local folders = fs.readDir(GoldenFormat.ROOT)
    table.sort(folders)
    for _, folder in folders do
        local path = `{GoldenFormat.ROOT}/{folder}`
        if fs.isDir(path) and (folder == "records" or string.match(folder, "^v%d+%.%d+%.%d+$") ~= nil) then
            local files = fs.readDir(path)
            table.sort(files)
            for _, file in files do
                if string.sub(file, -5) == ".json" then
                    local name = `{path}/{file}`
                    table.insert(cases, asCase(serde.decode("json", fs.readFile(name)), name))
                end
            end
        end
    end
    return cases
end

return listGolden
