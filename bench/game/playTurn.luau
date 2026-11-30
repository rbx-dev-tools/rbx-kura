-- One turn of a player: an action drawn by weight from the seeded source.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local gameActions = require("./gameActions")

local function playTurn(context: GameContextTypes.Context, slot: GameContextTypes.Slot, session: AdapterTypes.Session)
    local total = 0
    for _, action in GameFormat.ACTIONS do
        total += action.weight
    end
    local draw = context.random.range(0, total)
    for _, action in GameFormat.ACTIONS do
        draw -= action.weight
        if draw < 0 then
            gameActions[action.name](context, slot, session)
            return
        end
    end
end

return playTurn
