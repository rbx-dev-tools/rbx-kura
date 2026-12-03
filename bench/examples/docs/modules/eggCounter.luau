-- Shared data page: the smallest shared value, a counter the players of every server add to.
local Kura = require("../../../../src")
local Shared = require("../../../../modules/shared") -- shown: local Shared = require(game:GetService("ServerStorage").Packages.Shared)

return function(store: Kura.Store)
    --- page
    type Counter = { count: number }

    -- Before any player is loaded, on every server.
    local counters = Shared.create(store, { kind = "counter", default = { count = 0 } :: Counter })
    -- Runs inside the write, on what the key holds at that instant: never on a stale copy.
    local addOne = counters.operation({
        name = "Counter.addOne",
        run = function(counter, _: nil)
            counter.count += 1
            return counter, nil
        end,
    })

    -- Never yields: kept in the player's record first, then written within 6 seconds with the
    -- other adds of this server. Exactly once, even across a crash.
    local function eggHatched(userId: number)
        counters.applyFor(userId, "eggs", addOne, nil)
    end
    -- Yields when this server's copy is older than 30 seconds.
    local function eggsHatched(): number?
        local read = counters.readAsync("eggs")
        return if read.ok then read.value.count else nil
    end
    --- end

    return { eggHatched = eggHatched, eggsHatched = eggsHatched }
end
