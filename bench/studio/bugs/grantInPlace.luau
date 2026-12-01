-- A bug of a game, on purpose: it adds coins by changing the value `read` handed out, in place,
-- instead of returning a new value from `update`. The change would never be saved. The freeze of
-- values (requirement A10) makes it raise here, at the line of the game that made it.
local StudioTypes = require("../StudioTypes")

local function grantInPlace(game: StudioTypes.TestGame, id: number, amount: number)
    local coins = game.playerData.read(id, game.coins)
    if coins ~= nil then
        coins.balance += amount
    end
end

return grantInPlace
