-- Troubleshooting page: a clock or a random number comes in as an argument.
local Kura = require("../../../../src")

--- page
return function(store: Kura.Store)
    local visits = store.slice({ key = "visits", default = { last = 0 } })
    local mark = visits.operation({
        name = "Visits.mark",
        run = function(_data, now: number) -- not `os.time()` in here
            return { last = now }, nil
        end,
    })
    return function(userId: number): Kura.Result<nil>
        return store.apply(userId, mark, os.time())
    end
end
