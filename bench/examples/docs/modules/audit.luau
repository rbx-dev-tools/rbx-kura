-- Audit and switches page: the audit, posting its batches to a collector of the game.
local PlayerData = require("../../../../src")

-- `game` is `any` here: the standard platform the analysis runs on knows no Roblox global.
return function(playerData: PlayerData.PlayerData, services: PlayerData.Services, game: any)
    --- page
    local HttpService = game:GetService("HttpService")
    local collector: PlayerData.AuditSink = {
        -- May yield and may raise. A batch that raises, or is not answered for in 30 seconds, is
        -- counted as lost and never sent again.
        send = function(batch)
            HttpService:PostAsync("https://collector.example.com/economy", HttpService:JSONEncode(batch))
        end,
    }
    -- Before any player is loaded.
    local audit = PlayerData.createAudit(playerData, {
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        delay = services.tasks.delay,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
        server = services.server.jobId,
        build = services.server.build,
    }, collector)
    --- end
    return audit
end
