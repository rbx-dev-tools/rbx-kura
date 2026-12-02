-- Recipes page: actions a player may repeat only after a wait, kept across servers.
local Kura = require("../../../../src")

--- page
type Cooldowns = { nextAt: { [string]: number } }
type Start = { name: string, at: number }

-- The wait after each guarded operation, in seconds, by its name.
local SECONDS: { [string]: number } = { ["Emotes.wave"] = 10, ["Chests.open"] = 3600 }

-- Call it before any player is loaded. `now` answers seconds on one clock every server shares.
return function(store: Kura.Store, now: () -> number)
    local cooldowns = store.slice<<Cooldowns>>({ key = "cooldowns", default = { nextAt = {} } })
    -- Pure: the time is an argument, never read by the operation.
    local start = cooldowns.operation({
        name = "Cooldowns.start",
        run = function(data, began: Start)
            data.nextAt[began.name] = began.at + (SECONDS[began.name] or 0)
            return data, nil
        end,
    })
    local clear = cooldowns.operation({
        name = "Cooldowns.clear",
        run = function(data, name: string)
            data.nextAt[name] = nil
            return data, nil
        end,
    })

    -- Seconds left before `name` is allowed again, 0 when it is. Never more than the full wait:
    -- a time set by a server whose clock was ahead cannot make a wait longer.
    local function peek(userId: Kura.Id, name: string): number
        local held = store.read(userId, cooldowns)
        local nextAt = held and held.nextAt[name]
        return if nextAt ~= nil then math.clamp(nextAt - now(), 0, SECONDS[name] or 0) else 0
    end

    -- A guarded operation still waiting is refused with "Limited" before it runs.
    store.allow(function(request)
        local name = request.operation
        if name ~= nil and SECONDS[name] ~= nil and peek(request.id, name) > 0 then
            return "Limited"
        end
        return nil
    end)

    -- Applies a guarded operation and starts its wait, all or nothing.
    local function use<A, R>(userId: number, operation: Kura.Operation<A, R>, args: A): Kura.StepsResult
        return store.applyAll({
            store.step(userId, operation, args),
            store.step(userId, start, { name = operation.name, at = now() }),
        })
    end

    return { peek = peek, use = use, clear = clear }
end
