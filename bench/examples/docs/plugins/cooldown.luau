-- Writing a plug-in, level 2: a reusable plug-in written from scratch, a cooldown per player on
-- the operations a game names. It is built on `allow` and `observe` alone, as `rateLimit` is.
local Kura = require("../../../../src")

--- page
type Config = {
    -- The operations that wait, by name.
    operations: { string },
    -- How long a player waits between two of them.
    seconds: number,
}

type Cooldown = {
    -- Removes the hook and forgets every player.
    stop: () -> (),
}

local function createCooldown(store: Kura.Store, config: Config): Cooldown
    local counted: { [string]: boolean } = {}
    for _, name in config.operations do
        counted[name] = true
    end
    -- The clock the library runs on: the server's own, or the test world's in a spec.
    local clock = store.host.services.clocks.clock
    local last: { [Kura.Id]: number } = {}

    local stopAllow = store.allow(function(request)
        if request.operation == nil or not counted[request.operation] or request.origin ~= "game" then
            return nil
        end
        local now = clock()
        local before = last[request.id]
        if before ~= nil and now - before < config.seconds then
            return "Limited"
        end
        last[request.id] = now
        return nil
    end)
    -- Forget a player when their session ends on this server.
    local stopObserve = store.observe(function(id)
        return function()
            last[id] = nil
        end
    end)

    return {
        stop = function()
            stopAllow()
            stopObserve()
            table.clear(last)
        end,
    }
end
--- end

return createCooldown
