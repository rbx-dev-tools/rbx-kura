-- The player earns coins: value comes in.
local GameFormat = require("../GameFormat")
local GameTypes = require("../GameTypes")

local earn: GameTypes.Operation = function(data)
    data.earned += 1
    data.coins += GameFormat.EARN_COINS
    data.rev += 1
    return true
end

return earn
