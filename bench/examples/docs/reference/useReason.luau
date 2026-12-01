-- Reasons page: a call and what the game does with its answer.
local PlayerData = require("../../../../src")
local adviceFor = require("./adviceFor")

-- The standard platform the analysis runs on knows no `warn`.
local warn: (message: string) -> () = print

--- page
return function(
    playerData: PlayerData.PlayerData,
    buy: PlayerData.Operation<number, number>,
    show: (userId: number, message: string) -> ()
)
    return function(userId: number, price: number)
        local result = playerData.apply(userId, buy, price)
        if result.ok then
            show(userId, `{result.value} coins left`)
            return
        end
        -- Match on `result.reason`, never on `result`.
        local advice = adviceFor(result.reason)
        if advice == "tell" then
            show(userId, "You cannot buy this right now.")
        elseif advice == "retry" then
            show(userId, "Try again in a moment.")
        elseif advice == "fix" or advice == "operator" then
            warn(`{result.reason}: {tostring(result.detail)}`)
        end
    end
end
