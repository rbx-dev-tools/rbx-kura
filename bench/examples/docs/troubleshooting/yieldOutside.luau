-- Troubleshooting page: waiting before an operation, never inside it.
local PlayerData = require("../../../../src")

--- page
return function(
    playerData: PlayerData.PlayerData,
    earn: PlayerData.Operation<number, number>,
    rewardFor: (userId: number) -> number -- yields: a web request, a data store read
)
    return function(userId: number): PlayerData.Result<number>
        local amount = rewardFor(userId) -- wait here
        return playerData.apply(userId, earn, amount) -- then change, without waiting
    end
end
