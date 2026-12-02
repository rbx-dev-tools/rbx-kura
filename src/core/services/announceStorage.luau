-- Says, once, that an instance keeps its records in memory stores, or reads them from Roblox and
-- never writes them (requirement A18, design 35.3): one warning that names the cause and says the
-- data lasts until the server stops, and one event of the log
-- at the level `info` (X7), whether `debug` is on or not. The sink runs in a thread of its own, as
-- every event does (`logStep`), and one that raises is reported and stops nothing.
local ServiceTypes = require("./ServiceTypes")
local formatLog = require("../report/formatLog")
local safeRun = require("../../libraries/safeRun")

local function announceStorage(services: ServiceTypes.Services, cause: string, choice: ServiceTypes.StorageChoice)
    local report = services.report
    if choice == "readOnly" then
        report.warn(
            `read-only storage ({cause}): records are read from Roblox's data stores and never written, and the changes of this server last until it stops (A18)`
        )
    else
        report.warn(
            `memory stores in use ({cause}): nothing is saved to Roblox's data stores, and the data of this server lasts until it stops (A18)`
        )
    end
    local log = report.log
    if log == nil then
        return
    end
    local event: ServiceTypes.LogEvent = { level = "info", step = "storage", message = "", outcome = choice }
    event.message = `{formatLog(event)} cause={cause}`
    services.tasks.spawn(function()
        local failure = safeRun(log, event)
        if failure ~= nil then
            report.fail(`report.log raised: {failure.traceback}`)
        end
    end)
end

return announceStorage
