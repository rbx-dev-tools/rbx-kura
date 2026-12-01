-- Why a record was written by a newer build, or nil (S3, design 30.3): a slice this build declares
-- whose stored migration version is above its list of steps, or whose stored codec version is
-- above its list of codecs. With a `kind` (N7), only the slices records of that kind hold are
-- looked at; nil looks at every slice, as a tool does. For a retired slice the migration limit is one above its list, the
-- number its removal stores (S6). A slice this build does not declare is not looked at (S1).
local NamingTypes = require("../naming/NamingTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local holdsSlice = require("./holdsSlice")
local listsOf = require("./listsOf")

local function findNewerData(
    registry: SliceTypes.Registry,
    meta: RecordTypes.Meta,
    kind: NamingTypes.RecordKind?
): string?
    local versions, codecs = meta.versions or {}, meta.codecs or {}
    local keys: { string } = table.clone(registry.order)
    table.move(registry.retiredOrder or {}, 1, #(registry.retiredOrder or {}), #keys + 1, keys)
    for _, key in keys do
        local lists = listsOf(registry, key)
        if lists == nil or (kind ~= nil and not holdsSlice(lists.kind, kind)) then
            continue
        end
        local retired = registry.slices[key] == nil
        local steps = #lists.migrations + (if retired then 1 else 0)
        local version, codec = versions[key] or 0, codecs[key] or 0
        if version > steps then
            local what = if retired then "a retired slice" else "slice"
            return `the record holds {what} "{key}" at migration version {version}, and this build declares {#lists.migrations} steps`
        elseif codec > #lists.codecs then
            return `the record holds slice "{key}" at codec version {codec}, and this build declares {#lists.codecs} codecs`
        end
    end
    return nil
end

return findNewerData
