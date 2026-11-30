-- Games whose declarations a game's spec checks with `checkDeclarations` (requirement A15): one
-- that declares well, and one per collision. Outside `src/`, as a game's own code is, so the
-- place of each declaration is a line of this file: `checkDeclarations.spec` finds those lines
-- by their text.
local PlayerDataTypes = require("../../src/PlayerDataTypes")

type Coins = { balance: number }
type Declare = (playerData: PlayerDataTypes.PlayerData) -> ()

local EMPTY: Coins = { balance = 0 }

local function earn(data: Coins, amount: number): (Coins?, number)
    return { balance = data.balance + amount }, amount
end

local function wallet(playerData: PlayerDataTypes.PlayerData): PlayerDataTypes.Slice<Coins>
    return playerData.slice({ key = "coins", default = EMPTY })
end

local function shop(playerData: PlayerDataTypes.PlayerData)
    playerData.slice({ key = "coins", default = EMPTY })
end

local games: { [string]: Declare } = {
    fine = function(playerData: PlayerDataTypes.PlayerData)
        local coins = wallet(playerData)
        playerData.operation({ name = "Coins.earn", slice = coins, run = earn })
    end,
    sliceTwice = function(playerData: PlayerDataTypes.PlayerData)
        wallet(playerData)
        shop(playerData)
    end,
    operationTwice = function(playerData: PlayerDataTypes.PlayerData)
        local coins = wallet(playerData)
        playerData.operation({ name = "Coins.earn", slice = coins, run = earn })
        playerData.operation({ name = "Coins.earn", slice = coins, run = earn })
    end,
    zoneName = function(playerData: PlayerDataTypes.PlayerData)
        playerData.slice({ key = "inbox", default = EMPTY })
    end,
}

return games
