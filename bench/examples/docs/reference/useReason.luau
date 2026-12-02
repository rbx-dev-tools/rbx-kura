-- Reasons page: a call and what the game does with its answer.
local Kura = require("../../../../src")

-- The standard platform the analysis runs on knows no `warn`.
local warn: (message: string) -> () = print

--- page
return function(store: Kura.Store, buy: Kura.Operation<number, number>, show: (userId: number, message: string) -> ())
    return function(userId: number, price: number)
        local result = store.apply(userId, buy, price)
        if result.ok then
            show(userId, `{result.value} coins left`)
            return
        end
        -- Match on `result.reason`, never on `result`. Name the few cases the game cares
        -- about, and let `Kura.advice` sort the others.
        local reason: Kura.Reason = result.reason
        local advice = Kura.advice(reason)
        if reason == "Refused" then
            show(userId, "You cannot buy this right now.")
        elseif reason == "NotConfirmed" then
            show(userId, "The shop is closed for a moment.")
        elseif advice == "retry" then
            show(userId, "Try again in a moment.")
        elseif advice == "fix" or advice == "operator" then
            warn(`{reason}: {tostring(result.detail)}`)
        end
    end
end
