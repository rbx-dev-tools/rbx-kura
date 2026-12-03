-- API reference page, the slice handle: the calls that take a function of the slice's data, typed
-- by the slice. Each piece is shown under the heading of its call; the spec runs the whole file.
local Kura = require("../../../../src")

type Coins = { balance: number }
type Settings = { music: boolean }
type Stats = { playSeconds: number }

return function(store: Kura.Store, userId: number)
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local settings = store.slice<<Settings>>({ key = "settings", default = { music = true } })
    local stats = store.slice<<Stats>>({ key = "stats", default = { playSeconds = 0 } })
    local seen: { unknown } = {}
    --- page
    --- piece changed
    coins.changed(function(id, new, old, operation) -- at each change only
        print(id, old.balance, "->", new.balance, operation) -- operation: nil for an update
    end)
    --- end piece
    --- piece observe
    local stop = coins.observe(function(id, data) -- each held record now, then each change
        print(id, data.balance)
    end)
    --- end piece
    --- piece allow
    coins.allow(function(request) -- `store.allow`, for this slice only
        return if request.operation == "Coins.cheat" then "Refused" else nil
    end)
    --- end piece
    --- piece beforeSave
    local unsaved: { [Kura.Id]: number } = {} -- play time counted outside the slice
    stats.beforeSave(function(id, data) -- at each save, hand it over
        local seconds = unsaved[id]
        unsaved[id] = nil
        return if seconds then { playSeconds = data.playSeconds + seconds } else nil
    end)
    --- end piece
    --- end
    store.loadAsync(userId)
    unsaved[userId] = 30
    --- page
    --- piece update
    local updated = settings.update(userId, function(data) -- a plain change, with no operation
        data.music = false
        return data
    end)
    --- end piece
    --- piece keyDefault
    print(coins.key, coins.default.balance) -- coins 0
    --- end piece
    --- end
    table.insert(seen, updated)
    store.saveAsync(userId)
    table.insert(seen, store.read(userId, stats))
    stop()
    return seen
end
