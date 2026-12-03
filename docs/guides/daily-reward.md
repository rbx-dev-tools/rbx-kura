# Daily reward

A reward a player may claim once a day. Call this once, with your other declarations, before any player is loaded, and pass it the `earn` of your coins (the one of [Getting started](../getting-started.md), or of the [recipes setup](recipes.md#the-setup)). It returns the function your button calls.

<!-- example: recipes/dailyReward -->
```luau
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
```

=== "Answer"

    ```lua
    -- The first claim of the day: one result per step, in order (`claim` returns no value),
    -- and in `data` the value each step left in its slice.
    { ok = true, value = { [2] = 100 }, data = { { lastDay = 20833 }, { balance = 100 } } }
    -- A second claim the same day: nothing changed, and `step` says which step refused.
    {
        ok = false,
        reason = "Refused",
        detail = "AlreadyClaimed",
        step = {
            index = 1,
            operation = "Daily.claim",
            slice = "daily",
            cause = { kind = "refused", result = "AlreadyClaimed" },
        },
    }
    ```

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 0 }, "daily": { "lastDay": 0 } } }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 100 }, "daily": { "lastDay": 20833 } } }
    ```

How it works:

- The slice keeps the last day claimed, and `claim` refuses the same day again (`Refused`).
- `applyAll` marks the day and gives the coins together, or does neither.
- "Today" never comes from `os.time()`: an operation gets the day as an argument, and the day comes from a stamp of the data store service, the last write this server saw (or the load). The reward changes at midnight UTC. A player who stays online past midnight can claim once their record was saved after it, which the library does every few minutes.
