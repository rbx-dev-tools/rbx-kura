-- Troubleshooting page: waiting before an operation, never inside it.
local Kura = require("../../../../src")

--- page
return function(
    store: Kura.Store,
    earn: Kura.Operation<number, number>,
    rewardFor: (userId: number) -> number -- yields: a web request, a data store read
)
    return function(userId: number): Kura.Result<number>
        local amount = rewardFor(userId) -- wait here
        return store.apply(userId, earn, amount) -- then change, without waiting
    end
end
