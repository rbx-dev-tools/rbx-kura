-- The newest pair of versions of every live slice a registry declares (design 30.5): the length of
-- its codec list and of its migration list, what a save writes with `rollout = "atOnce"`, and the
-- switch of that pair. The tool that rolls a build out reads it to switch on the pairs of the
-- build once every server runs it. A retired slice is never written, so it has no pair.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")
local pairSwitch = require("./pairSwitch")

local function schemaOf(registry: SliceTypes.Registry): PlayerDataTypes.Schema
    local schema: PlayerDataTypes.Schema = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local codec, version = #entry.codecs, #entry.migrations
        schema[key] = { codec = codec, version = version, switch = pairSwitch(key, codec, version) }
    end
    return schema
end

return schemaOf
