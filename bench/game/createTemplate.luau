-- The data of a player who never played.
local GameTypes = require("./GameTypes")

local function createTemplate(): GameTypes.GameData
    return {
        rev = 0,
        earned = 0,
        coins = 0,
        items = {},
        sent = {},
        received = {},
        deposits = {},
        purchases = {},
        refunds = {},
        notes = {},
        migrations = {},
    }
end

return createTemplate
