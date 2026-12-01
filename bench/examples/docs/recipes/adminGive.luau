-- Recipes page: an admin gives coins to a player who is here, or offline.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>)
    local grant = coins.operation({
        name = "Admin.giveCoins", -- named, so the audit shows it
        category = "Admin",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    -- Yields. Check who asks before calling it.
    return function(userId: number, amount: number): string
        if playerData.sessionOf(userId) ~= nil then
            return if playerData.apply(userId, grant, amount).ok then "Given." else "Refused."
        end
        -- "quiet" takes a record nobody uses, and never asks another server for it.
        local loaded = playerData.loadAsync(userId, nil, "quiet")
        if not loaded.ok then
            return `Not given: {loaded.reason}.` -- "Held": playing on another server
        end
        local given = playerData.apply(userId, grant, amount)
        local saved = playerData.releaseAsync(loaded.value)
        if given.ok and saved == "Saved" then
            return "Given."
        end
        return `Check the record before trying again (save: {saved}).`
    end
end
