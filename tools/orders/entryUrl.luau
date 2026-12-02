-- The Open Cloud address of a record's entry in a standard data store (default scope): the entry
-- itself, or with `create` the collection a new entry is created in under the key's id. The store
-- and the key were checked against `CloudOrderFormat.NAME_PATTERN`, so nothing needs escaping.
local CloudFormat = require("../../bench/cloud/CloudFormat")
local CloudOrderTypes = require("./CloudOrderTypes")

local function entryUrl(target: CloudOrderTypes.Target, create: boolean): string
    local entries = `{CloudFormat.CLOUD_V2}/universes/{target.universeId}/data-stores/{target.store}/entries`
    return if create then `{entries}?id={target.key}` else `{entries}/{target.key}`
end

return entryUrl
