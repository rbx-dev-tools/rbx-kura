-- The numbered snapshot files of one slice's folder (design 30.8): the entries of its
-- `serializer<n>.json` files and the versions of its `v<m>.json` files, each in ascending order. A
-- name of another form is not looked at.
local TestingFormat = require("./TestingFormat")
local TestingTypes = require("./TestingTypes")

local function sliceFiles(files: TestingTypes.SnapshotFiles, folder: string): TestingTypes.SliceFiles
    local found: TestingTypes.SliceFiles = { serializers = {}, versions = {} }
    for _, name in files.list(folder) do
        local serializer = string.match(name, TestingFormat.SERIALIZER_FILE)
        local version = string.match(name, TestingFormat.VERSION_FILE)
        if serializer ~= nil then
            table.insert(found.serializers, tonumber(serializer) :: number) -- digits, matched above
        elseif version ~= nil then
            table.insert(found.versions, tonumber(version) :: number) -- digits, matched above
        end
    end
    table.sort(found.serializers)
    table.sort(found.versions)
    return found
end

return sliceFiles
