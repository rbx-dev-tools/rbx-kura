-- Every `pesde.toml` of the repository with its version: the workspace, the core, each module.
local PackageFormat = require("../packages/PackageFormat")
local ReleaseTypes = require("./ReleaseTypes")
local fs = require("@lune/fs")
local listMembers = require("../packages/listMembers")
local readVersion = require("./readVersion")

local function listManifests(root: string): { ReleaseTypes.Manifest }
    local folders = { "." }
    for _, member in listMembers(root) do
        table.insert(folders, member.folder)
    end
    local manifests: { ReleaseTypes.Manifest } = {}
    for _, folder in folders do
        local text = fs.readFile(`{root}/{folder}/{PackageFormat.MANIFEST}`)
        table.insert(manifests, { folder = folder, version = readVersion(text) })
    end
    return manifests
end

return listManifests
