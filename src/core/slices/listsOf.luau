-- The two lists of a declared slice, live or retired, or nil when the registry declares no slice
-- under that key.
local SliceTypes = require("./SliceTypes")

local function listsOf(registry: SliceTypes.Registry, key: string): SliceTypes.Lists?
    local live = registry.slices[key]
    if live ~= nil then
        return { key = key, kind = live.kind, migrations = live.migrations, serializers = live.serializers }
    end
    local retired = if registry.retired ~= nil then registry.retired[key] else nil
    if retired ~= nil then
        return { key = key, kind = retired.kind, migrations = retired.migrations, serializers = retired.serializers }
    end
    return nil
end

return listsOf
