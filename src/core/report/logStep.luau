-- Emits the `debug` event of one protocol step (requirement X7): the fields of the session it is
-- about, those the step adds, and the message built from them, to `report.log`. Nothing happens
-- while `debug` is off, or when the services have no log: a caller that builds costly fields asks
-- `context.debug` first. A sink that raises is reported once per raise and stops nothing, and a
-- sink that yields holds nothing.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local formatLog = require("./formatLog")
local safeRun = require("../../libraries/safeRun")

local function logStep(
    context: SessionTypes.Context,
    step: ServiceTypes.LogStep,
    session: SessionTypes.Session?,
    fields: ServiceTypes.LogFields
)
    local log = context.services.report.log
    if not context.debug or log == nil then
        return
    end
    local handle: PlayerDataTypes.Session? = if session ~= nil then session.handle else nil
    local event: ServiceTypes.LogEvent = {
        level = "debug",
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
    event.message = formatLog(event)
    -- The sink runs in its own thread: a sink that yields (a game's logger that sends over HTTP)
    -- never holds the step that logs, which may be inside a call that promises not to yield
    -- (`applyDelivery`, an operation). Spawned at once, so the events keep their order.
    context.services.tasks.spawn(function()
        local failure = safeRun(log, event)
        if failure ~= nil then
            context.raise(`report.log raised: {failure.traceback}`)
        end
    end)
end

return logStep
