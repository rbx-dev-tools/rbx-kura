-- Every member of the workspace with its manifest: the core, then each folder of `modules/` that
-- holds a `pesde.toml`, in a stable order.
local PackageFormat = require("./PackageFormat")
local PackageTypes = require("./PackageTypes")
local fs = require("@lune/fs")
local readManifest = require("./readManifest")

local function listMembers(root: string): { PackageTypes.Member }
    local function member(folder: string): PackageTypes.Member
        local text = fs.readFile(`{root}/{folder}/{PackageFormat.MANIFEST}`)
        return { folder = folder, manifest = readManifest(text) }
    end
    local members = { member(PackageFormat.CORE) }
    local names = fs.readDir(`{root}/{PackageFormat.MODULES}`)
    table.sort(names)
    for _, name in names do
        local folder = `{PackageFormat.MODULES}/{name}`
        if fs.isFile(`{root}/{folder}/{PackageFormat.MANIFEST}`) then
            table.insert(members, member(folder))
        end
    end
    return members
end

return listMembers
