-- The newest pair of versions of every live slice a registry declares (design 30.5): the length of
-- its serializer list and of its migration list, what a save writes with `rollout = "atOnce"`, and the
-- switch of that pair. The tool that rolls a build out reads it to switch on the pairs of the
-- build once every server runs it. A retired slice is never written, so it has no pair.
local KuraTypes = require("../../KuraTypes")
local SliceTypes = require("./SliceTypes")
local pairSwitch = require("./pairSwitch")

local function schemaOf(registry: SliceTypes.Registry): KuraTypes.Schema
    local schema: KuraTypes.Schema = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local serializer, version = #entry.serializers, #entry.migrations
        schema[key] = { serializer = serializer, version = version, switch = pairSwitch(key, serializer, version) }
    end
    return schema
end

return schemaOf
