-- Says, once, that an instance keeps its records in memory stores (requirement A18): one warning
-- that names the cause and says the data lasts until the server stops, and one event of the log
-- at the level `info` (X7), whether `debug` is on or not. The sink runs in a thread of its own, as
-- every event does (`logStep`), and one that raises is reported and stops nothing.
local ServiceTypes = require("./ServiceTypes")
local formatLog = require("../report/formatLog")
local safeRun = require("../../libraries/safeRun")

local function announceStorage(services: ServiceTypes.Services, cause: string)
    local report = services.report
    report.warn(
        `memory stores in use ({cause}): nothing is saved to Roblox's data stores, and the data of this server lasts until it stops (A18)`
    )
    local log = report.log
    if log == nil then
        return
    end
    local event: ServiceTypes.LogEvent = { level = "info", step = "storage", message = "", outcome = "memory" }
    event.message = `{formatLog(event)} cause={cause}`
    services.tasks.spawn(function()
        local failure = safeRun(log, event)
        if failure ~= nil then
            report.fail(`report.log raised: {failure.traceback}`)
        end
    end)
end

return announceStorage
