-- Whether the request budget of this server is too low for a write that can wait (requirement
-- E3): a delivery first reads `GetRequestBudgetForRequestType` through the budget port, and is put
-- off while either budget a committing UpdateAsync draws on is under the floor the core keeps for
-- the saves of its sessions. With no budget port (a memory world) nothing is read and nothing
-- waits. The rule of the shared pump (`modules/shared/pumpQueue.luau`): the plug-in surface carries
-- no helper for it, and its 1.0 snapshot is frozen.
local Kura = require("./roblox_packages/Kura")

local function budgetIsLow(services: Kura.Services): boolean
    local port = services.budget
    if port == nil then
        return false
    end
    local floor = Kura.internal.BUDGET_FLOOR
    return port.available("UpdateAsync") < floor or port.available("SetIncrementAsync") < floor
end

return budgetIsLow
