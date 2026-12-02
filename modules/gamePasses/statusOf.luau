-- The status of a pass from what the platform answered (section 0): `Owned` only when bought;
-- `Active` alone is a free trial, which never grants anything permanent (T7).
local GamePassTypes = require("./GamePassTypes")

local function statusOf(ownership: GamePassTypes.Ownership): GamePassTypes.Status
    if ownership.owned then
        return "Owned"
    elseif ownership.active then
        return "Trial"
    end
    return "None"
end

return statusOf
