-- The audit module (design 11.5, requirements A4, I2, I5): every operation applied becomes one
-- event, handed to `sink` in batches. Created before any player is loaded.
--
--   local audit = PlayerData.createAudit(playerData, { send = function(batch) ... end })
--
-- It runs on the services of the instance (`playerData.host.services`): its clocks and tasks, its
-- reports, and the job id and build of the server, which every batch carries.
local AuditTypes = require("./AuditTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local runAudit = require("./runAudit")

local function createAudit(
    playerData: PlayerDataTypes.PlayerData,
    sink: AuditTypes.Sink,
    config: AuditTypes.Config?
): AuditTypes.Audit
    local services = playerData.host.services
    return runAudit(playerData, {
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        delay = services.tasks.delay,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
        server = services.server.jobId,
        build = services.server.build,
    }, sink, config)
end

return createAudit
