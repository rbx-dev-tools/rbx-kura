-- Writing a plug-in page: the smallest plug-in, a log line for every coin that moves.
local Kura = require("../../../../src")

return function(gameStore: Kura.Store, print: (line: string) -> ())
    --- page
    -- A plug-in is a function that takes the store, adds hooks, and returns how to remove them.
    local function createCoinLog(store: Kura.Store, log: (line: string) -> ()): () -> ()
        -- After every operation that changed something.
        return store.signals.applied.connect(function(event)
            local moved = event.deltas.coins -- what moved under the valuable named `coins`
            if moved ~= nil then
                log(`{event.operation}: {moved} coins for {event.id}, {event.balances.coins} now`)
            end
        end)
    end

    -- In the game, before any player is loaded.
    local stopLog = createCoinLog(gameStore, print) -- shown: local stopLog = createCoinLog(store, print)
    --- end

    return stopLog
end
