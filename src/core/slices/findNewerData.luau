-- Why a record was written by a newer build, or nil (S3, design 30.3): a slice this build declares
-- whose stored migration version is above its list of steps, or whose stored codec version is
-- above its list of codecs. A slice this build does not declare is not looked at (S1).
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")

local function findNewerData(registry: SliceTypes.Registry, meta: RecordTypes.Meta): string?
    local versions, codecs = meta.versions or {}, meta.codecs or {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local version, codec = versions[key] or 0, codecs[key] or 0
        if version > #entry.migrations then
            return `the record holds slice "{key}" at migration version {version}, and this build declares {#entry.migrations} steps`
        elseif codec > #entry.codecs then
            return `the record holds slice "{key}" at codec version {codec}, and this build declares {#entry.codecs} codecs`
        end
    end
    return nil
end

return findNewerData
