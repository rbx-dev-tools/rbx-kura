-- Recipes page: a reward a player may claim once a day.
local Kura = require("../../../../src")

--- page
return function(store: Kura.Store, earn: Kura.Operation<number, nil>)
    local daily = store.slice({ key = "daily", default = { lastDay = 0 } })
    -- The day is an argument: an operation never reads a clock.
    local claim = daily.operation({
        name = "Daily.claim",
        run = function(data, today: number): ({ lastDay: number }?, string?)
            if data.lastDay >= today then
                return nil, "AlreadyClaimed"
            end
            data.lastDay = today
            return data, nil
        end,
    })
    return function(userId: number): Kura.StepsResult
        -- "Now" is a stamp of the data store service, never `os.time()`: the last write the
        -- server saw, or the load.
        local info = store.info(userId)
        local now = if info ~= nil then math.max(info.loaded or 0, info.updated or 0) else 0
        if now == 0 then
            return { ok = false, reason = "NotLoaded", detail = "the record has no stamp yet" }
        end
        -- All or nothing: the day is marked and the coins arrive, or neither happens.
        return store.applyAll({
            store.step(userId, claim, now // 86400),
            store.step(userId, earn, 100),
        })
    end
end
