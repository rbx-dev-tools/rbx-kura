-- The audit module (design 11.5, requirements A4, I2, I5): every operation applied becomes one
-- event, handed to `sink` in batches. Created before any player is loaded.
--
--   local audit = Audit.create(store, { send = function(batch) ... end })
--
-- It runs on the services of the instance (`Kura.internal.hostOf(store).services`): its clocks and tasks, its
-- reports, and the job id and build of the server, which every batch carries.
local AuditTypes = require("./AuditTypes")
local Kura = require("./roblox_packages/Kura")
local runAudit = require("./runAudit")

local function createAudit(store: Kura.Store, sink: AuditTypes.Sink, config: AuditTypes.Config?): AuditTypes.Audit
    local services = Kura.internal.hostOf(store).services
    return runAudit(store, {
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
