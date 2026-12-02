-- Emits an event of the log at the level `info` or `warn` (requirement X7), whether `debug` is on
-- or not: what a game must be able to see without switching the debug events on, such as a value
-- the library changed or refused on its own (a record cleared on join, a lowered amount, a refused
-- `beforeSave` value, a repaired index). The fields of the session it is about come first, then
-- `detail`, free text for the reader, at the end of the message. The sink runs in a thread of its
-- own, as every event does (`logStep`); one that raises is reported and stops nothing.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local formatLog = require("./formatLog")
local safeRun = require("../../libraries/safeRun")

local function logEvent(
    context: SessionTypes.Context,
    level: ServiceTypes.LogLevel,
    step: ServiceTypes.LogStep,
    session: SessionTypes.Session?,
    fields: ServiceTypes.LogFields,
    detail: string?
)
    local log = context.services.report.log
    if log == nil then
        return
    end
    local handle: KuraTypes.Session? = if session ~= nil then session.handle else nil
    local event: ServiceTypes.LogEvent = {
        level = level,
        step = step,
        message = "",
        record = if handle ~= nil then handle.record else nil,
        user = if handle ~= nil then handle.id else nil,
        session = if handle ~= nil then handle.sessionId else nil,
        epoch = if session ~= nil and context.mode == "session" then session.epoch else nil,
        outcome = fields.outcome,
        operation = fields.operation,
        counterpart = fields.counterpart,
        transaction = fields.transaction,
        durations = fields.durations,
    }
    event.message = if detail ~= nil then `{formatLog(event)} {detail}` else formatLog(event)
    -- Spawned at once, so the events keep their order; a sink that yields (a logger that sends
    -- over HTTP) never holds the step that logs, which may be inside a call that never yields.
    context.services.tasks.spawn(function()
        local failure = safeRun(log, event)
        if failure ~= nil then
            context.raise(`report.log raised: {failure.traceback}`)
        end
    end)
end

return logEvent
