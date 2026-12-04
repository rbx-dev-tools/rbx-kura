-- Recipes page, "See problems during a playtest": the problem signal, sent to a webhook with a
-- rate limit, and the debug log of one player for a while. `game` and `task` are the Roblox
-- globals, `any` here: the standard platform the analysis runs on knows no Roblox type. `now`
-- stands for `os.time`, which the spec moves.
local Kura = require("../../../../src")

return function(store: Kura.Store, game: any, task: any, now: () -> number)
    --- page
    --- piece connect
    store.signals.problem.connect(function(problem)
        print(problem.kind, problem.key, problem.detail) -- SaveFailed  u1234567890  the save failed (...)
    end)
    --- end piece
    --- piece webhook
    local HttpService = game:GetService("HttpService")
    local WEBHOOK_URL = "https://example.com/your-webhook" -- yours: a Discord or Guilded webhook, your server
    local PER_MINUTE = 10
    local clock = now -- shown: local clock = os.time

    local minute, sent = -1, 0
    store.signals.problem.connect(function(problem)
        -- An outage brings a burst: ten a minute, then one line that says the rest is in the console.
        local thisMinute = math.floor(clock() / 60)
        if thisMinute ~= minute then
            minute, sent = thisMinute, 0
        end
        sent += 1
        local text = `{problem.kind} {problem.store}/{problem.key or "-"} on {problem.server}: {problem.detail}`
        if sent == PER_MINUTE + 1 then
            text = "more problems this minute: see the server console"
        elseif sent > PER_MINUTE then
            return
        end
        -- A listener never yields: the request goes in a thread of its own.
        task.spawn(function()
            pcall(HttpService.PostAsync, HttpService, WEBHOOK_URL, HttpService:JSONEncode({ content = text }))
        end)
    end)
    --- end piece
    --- piece trace
    -- From an admin command or a live config: the debug log of one player, then off on its own.
    local function tracePlayer(userId: number, minutes: number)
        store.setDebug(true, { userId })
        task.delay(minutes * 60, function()
            store.setDebug(false)
        end)
    end
    --- end piece
    --- end
    return { tracePlayer = tracePlayer }
end
