-- E4: closing saves everything that can be saved. When the BindToClose callbacks of a server
-- return, no release that the game had started may still be in flight: a server that lets go of
-- its 30 seconds while a release is on its way loses it. The shutdown times are measured, and a
-- server killed at the 30 second limit is counted.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkShutdown: InvariantTypes.Check = function(facts, report)
    -- Releases in flight, by server then user.
    local releasing: { [string]: { [number]: number } } = {}
    local metrics = report.metrics
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server and user and event.kind == "releaseStart" then
            releasing[server] = releasing[server] or {}
            releasing[server][user] = event.t
        elseif server and user and event.kind == "releaseEnd" then
            releasing[server][user] = nil
        elseif server and event.kind == "shutdownEnd" then
            metrics.maxShutdownSeconds = math.max(metrics.maxShutdownSeconds, event.amount or 0)
            if event.result == "killed" then
                metrics.shutdownsKilled += 1
            else
                for _, pending in sortedKeys(releasing[server] or {}) do
                    table.insert(report.violations, {
                        id = "E4",
                        rule = "BindToClose returned while a release was still in flight",
                        t = event.t,
                        server = server,
                        user = pending,
                        detail = `the release started at {releasing[server][pending]}`,
                    })
                end
            end
        end
    end
end

return checkShutdown
