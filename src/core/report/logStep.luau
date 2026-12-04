-- Emits the `debug` event of one protocol step (requirement X7): the fields of the session it is
-- about, those the step adds, and the message built from them, to `report.log` (`logEvent`).
-- Nothing happens while `debug` is off, or when the services have no log: a caller that builds
-- costly fields asks `context.debug` first. While `setDebug` names records (`debugIds`), only the
-- steps of their sessions are emitted. A sink that raises is reported once per raise and
-- stops nothing, and a sink that yields holds nothing.
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local logEvent = require("./logEvent")

local function logStep(
    context: SessionTypes.Context,
    step: ServiceTypes.LogStep,
    session: SessionTypes.Session?,
    fields: ServiceTypes.LogFields
)
    if not context.debug then
        return
    end
    local only = context.debugIds
    if only ~= nil and (session == nil or not only[session.id]) then
        return
    end
    logEvent(context, "debug", step, session, fields, nil)
end

return logStep
