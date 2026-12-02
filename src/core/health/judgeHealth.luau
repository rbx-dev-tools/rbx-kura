-- The health of the data stores from what one window counted (requirement A32, design 32.3).
-- Pure.
local HealthFormat = require("./HealthFormat")
local HealthTypes = require("./HealthTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

local function judgeHealth(window: HealthTypes.Window): PlayerDataTypes.Health
    local incidents = window.incidents
    if
        incidents >= HealthFormat.OUTAGE_INCIDENTS
        and incidents >= HealthFormat.OUTAGE_SHARE * math.max(window.calls, 1)
    then
        return "Outage"
    elseif incidents >= HealthFormat.DEGRADED_INCIDENTS or window.held then
        return "Degraded"
    end
    return "Healthy"
end

return judgeHealth
