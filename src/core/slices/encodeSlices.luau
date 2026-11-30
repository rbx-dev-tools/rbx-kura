-- The live values of a session as a data store keeps them: each declared slice through its codec,
-- when it has one. Values are immutable, so a slice with no codec is stored as it is and the
-- snapshot of a save costs nothing.
--
-- The stored form is validated before it is sent (I6, design 22): a form the service would refuse
-- raises here, with the slice and the path, and the save fails without sending anything, instead
-- of raising inside the call while the other side of a transfer saves.
local SliceTypes = require("./SliceTypes")
local validateSerialized = require("./validateSerialized")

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
        local problem = validateSerialized(stored[key])
        if problem ~= nil then
            error(`slice "{key}" has a stored form a data store refuses: {problem}`, 0)
        end
    end
    return stored
end

return encodeSlices
