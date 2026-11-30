-- The live values of a session as a data store keeps them: each declared slice through its codec,
-- when it has one. Values are immutable, so a slice with no codec is stored as it is and the
-- snapshot of a save costs nothing.
local SliceTypes = require("./SliceTypes")

local function encodeSlices(registry: SliceTypes.Registry, data: { [string]: unknown }): { [string]: unknown }
    local stored: { [string]: unknown } = {}
    for _, key in registry.order do
        local value = data[key]
        local encode = registry.slices[key].encode
        if value ~= nil and encode ~= nil then
            stored[key] = encode(value)
        else
            stored[key] = value
        end
    end
    return stored
end

return encodeSlices
