-- Every slice a registry declares, in the order the snapshot checks walk them: the retired slices
-- first, then the live ones, each in the order they were declared, as the seal orders them
-- (design 30.13).
local SliceTypes = require("../core/slices/SliceTypes")

local function sliceKeys(registry: SliceTypes.Registry): { string }
    local keys: { string } = table.clone(registry.retiredOrder or {})
    table.move(registry.order, 1, #registry.order, #keys + 1, keys)
    return keys
end

return sliceKeys
