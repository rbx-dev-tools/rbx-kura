-- What is wrong with the versions of the manifests: every one must be the version of the core
-- (`src`), and a tag, when one is given, must be `v` followed by it. Pure.
local PackageFormat = require("../packages/PackageFormat")
local ReleaseTypes = require("./ReleaseTypes")

local function checkVersions(manifests: { ReleaseTypes.Manifest }, tag: string?): { string }
    local core: string? = nil
    for _, manifest in manifests do
        if manifest.folder == PackageFormat.CORE then
            core = manifest.version
        end
    end
    if core == nil then
        return { "the core has no version" }
    end
    local problems: { string } = {}
    for _, manifest in manifests do
        if manifest.version ~= core then
            table.insert(problems, `{manifest.folder} is at {manifest.version or "no version"}, the core at {core}`)
        end
    end
    if tag ~= nil and tag ~= `v{core}` then
        table.insert(problems, `the tag {tag} is not v{core}`)
    end
    return problems
end

return checkVersions
