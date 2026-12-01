-- A bug of a game, on purpose: it spends coins with a plain `update` instead of a named operation,
-- so value leaves the record unseen by the checks of operations. In Studio the update raises
-- (requirement A3, `strictUpdates`).
local StudioTypes = require("../StudioTypes")

local function spendByUpdate(game: StudioTypes.TestGame, id: number, amount: number)
    game.playerData.update(id, game.coins, function(data: StudioTypes.Coins): StudioTypes.Coins?
        return { balance = data.balance - amount }
    end)
end

return spendByUpdate
