-- Waits, on the director thread, until a trade a story started is settled or `timeout` seconds have
-- passed, and returns its status. A story that picks its next move from what the records hold waits
-- for the move before.
local TradeTypes = require("./TradeTypes")

local STEP = 0.1

local function awaitTrade(stage: TradeTypes.Stage, trade: TradeTypes.Trade?, timeout: number): string
    if trade == nil then
        return "refused"
    end
    local waited = 0
    while trade.pending.status() == "pending" and waited < timeout do
        stage.sleep(STEP)
        waited += STEP
    end
    return trade.pending.status()
end

return awaitTrade
