-- API reference page, the hooks and signals of the store: what a game asks to be called with.
-- Each piece is shown under the heading of its call; the spec runs the whole file.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    local heard: { string } = {}
    --- page
    --- piece observe
    store.observe(function(id) -- every record held here, now and later
        print("held", id)
        return function() -- when its session ends
            print("gone", id)
        end
    end)
    --- end piece
    --- piece allow
    local shopOpen = false
    store.allow(function(request) -- before each operation and update of the game
        if request.operation == "Coins.spend" and not shopOpen then
            return "Closed" -- the call is refused with this reason
        end
        return nil
    end)
    --- end piece
    --- piece beforeSave
    store.beforeSave(function(id, last, reason) -- before each save of a held record
        if last then
            print(id, "leaves:", reason) -- the final save here: "Left", "Teleported"...
        end
    end)
    --- end piece
    --- piece signals
    store.signals.saved.connect(function(id, outcome) -- returns the function that disconnects
        print(id, "saved:", outcome)
    end)
    --- end piece
    --- piece problem
    store.signals.problem.connect(function(problem) -- every problem, also printed as one line
        if problem.kind == "TradeStuck" then
            print("trade", problem.transaction, "stuck on", problem.store, problem.key)
        end
    end)
    --- end piece
    --- end
    store.signals.saved.connect(function(_, outcome)
        table.insert(heard, outcome)
    end)
    return heard
end
