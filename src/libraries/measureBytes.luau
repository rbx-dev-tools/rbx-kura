-- The size of a storable value in bytes, as Roblox counts it against the limit of a key: the length
-- of the value through the JSON encoder of the services (HttpService:JSONEncode in Roblox, its
-- emulation in the bench), so the figure is Roblox's own and nothing here reimplements it. With no
-- encoder (a memory world), the size is estimated (estimateBytes). Call it on a storable value.
local estimateBytes = require("./estimateBytes")

local function measureBytes(value: unknown, encodeJson: ((value: unknown) -> string)?): number
    if encodeJson ~= nil then
        return #encodeJson(value)
    end
    return estimateBytes(value)
end

return measureBytes
