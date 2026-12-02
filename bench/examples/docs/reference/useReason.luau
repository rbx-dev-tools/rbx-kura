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
        -- about; the table below says what each other one asks for.
        local reason: Kura.Reason = result.reason
        if reason == "Refused" then
            show(userId, "You cannot buy this right now.")
        elseif reason == "NotLoaded" or reason == "NotConfirmed" or reason == "Busy" then
            show(userId, "Try again in a moment.")
        else
            warn(`{reason}: {tostring(result.detail)}`)
        end
    end
end
