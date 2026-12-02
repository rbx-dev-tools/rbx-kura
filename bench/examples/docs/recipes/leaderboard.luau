-- Recipes page: a leaderboard fed by the `applied` signal.
local Kura = require("../../../../src")

-- `game` and `task` are `any` here: the standard platform the analysis runs on knows no Roblox
-- global.
return function(store: Kura.Store, game: any, task: any)
    --- page
    local board = game:GetService("DataStoreService"):GetOrderedDataStore("coinsBoard")
    -- The latest balance of each player since the last flush: one write per player per minute.
    local waiting: { [number]: number } = {}

    -- Fires after every operation that changed something. A plain `update` does not fire it.
    store.signals.applied.connect(function(event)
        local userId, balance = event.id, event.balances.coins -- the total named "coins"
        if type(userId) == "number" and balance ~= nil then
            waiting[userId] = balance
        end
    end)

    task.spawn(function()
        while true do
            task.wait(60)
            local batch = waiting
            waiting = {}
            for userId, balance in batch do
                pcall(board.SetAsync, board, tostring(userId), balance)
            end
        end
    end)
    --- end
end
