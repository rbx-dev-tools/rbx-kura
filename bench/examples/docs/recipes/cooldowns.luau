-- Recipes page: actions a player may repeat only after a wait, kept across servers.
local PlayerData = require("../../../../src")

--- page
type Cooldowns = { nextAt: { [string]: number } }
type Start = { name: string, at: number }

-- The wait after each guarded operation, in seconds, by its name.
local SECONDS: { [string]: number } = { ["Emotes.wave"] = 10, ["Chests.open"] = 3600 }

-- Call it before any player is loaded. `now` answers seconds on one clock every server shares.
return function(playerData: PlayerData.PlayerData, now: () -> number)
    local cooldowns = playerData.slice<<Cooldowns>>({ key = "cooldowns", default = { nextAt = {} } })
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
    local function peek(userId: PlayerData.Id, name: string): number
        local held = playerData.read(userId, cooldowns)
        local nextAt = held and held.nextAt[name]
        return if nextAt ~= nil then math.clamp(nextAt - now(), 0, SECONDS[name] or 0) else 0
    end

    -- A guarded operation still waiting is refused with "Limited" before it runs.
    playerData.allow(function(request)
        local name = request.operation
        if name ~= nil and SECONDS[name] ~= nil and peek(request.id, name) > 0 then
            return "Limited"
        end
        return nil
    end)

    -- Applies a guarded operation and starts its wait, all or nothing.
    local function use<A, R>(userId: number, operation: PlayerData.Operation<A, R>, args: A): PlayerData.StepsResult
        return playerData.applyAll({
            playerData.step(userId, operation, args),
            playerData.step(userId, start, { name = operation.name, at = now() }),
        })
    end

    return { peek = peek, use = use, clear = clear }
end
