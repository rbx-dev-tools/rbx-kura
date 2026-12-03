-- Reacting to changes page: a cooldown per player on the operations a game names, ordinary game
-- code on `allow`, with `observe` to forget the players who left.
local Kura = require("../../../../src")

--- page
type Config = {
    -- The operations that wait, by name.
    operations: { string },
    -- How long a player waits between two of them.
    seconds: number,
    -- Seconds that only go forward: `os.clock` in a game, the clock of the test world in a spec.
    clock: () -> number,
}

local function createCooldown(store: Kura.Store, config: Config): () -> ()
    local counted: { [string]: boolean } = {}
    for _, name in config.operations do
        counted[name] = true
    end
    local last: { [Kura.Id]: number } = {}

    -- Before an operation: returning a reason refuses it.
    local stopAllow = store.allow(function(request)
        if request.operation == nil or not counted[request.operation] or request.origin ~= "game" then
            return nil
        end
        local now = config.clock()
        local before = last[request.id]
        if before ~= nil and now - before < config.seconds then
            return "Limited"
        end
        last[request.id] = now
        return nil
    end)
    --- piece cleanup
    -- `observe` calls this for every player held, and what it returns when their session ends.
    local stopObserve = store.observe(function(id)
        return function()
            last[id] = nil
        end
    end)
    --- end piece

    return function()
        stopAllow()
        stopObserve()
        table.clear(last)
    end
end
--- end

return createCooldown
