-- Troubleshooting page: a clock or a random number comes in as an argument.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData)
    local visits = playerData.slice({ key = "visits", default = { last = 0 } })
    local mark = visits.operation({
        name = "Visits.mark",
        run = function(_data, now: number) -- not `os.time()` in here
            return { last = now }, nil
        end,
    })
    return function(userId: number): PlayerData.Result<nil>
        return playerData.apply(userId, mark, os.time())
    end
end
