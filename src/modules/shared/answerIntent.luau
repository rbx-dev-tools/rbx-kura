-- Applies what the key answered for an intent to the player's record (design 34.5, step 3), in one
-- change of memory: `give` when the shared write applied, `giveBack` when it was refused, nothing
-- when the key cannot tell; then the intent leaves the zone, and the next save carries both. The
-- `Pending` of `applyFor` settles with the answer.
--
-- A session that ended first keeps the intent in its record: the next load finishes it, and the
-- `Pending` settles `unresolved` with `SessionEnded`. A `give` refused for a reason that passes (a
-- transaction holds the slice, the record is being released) leaves the intent to be asked again;
-- one refused for good is a defect of the game, reported, and the intent stays in the record.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local readZone = require("./readZone")
local resultOfAnswer = require("./resultOfAnswer")

local function answerIntent(
    state: SharedTypes.State,
    session: PlayerDataTypes.Session,
    waiting: SharedTypes.Waiting,
    answer: SharedTypes.Answer
)
    local host = state.host
    local seq = tostring(waiting.sent.seq)
    local id = `{session.sessionId}#{seq}`
    local control = state.controls[id]
    local queued = state.queued[session.sessionId]
    if not host.isHeld(session) then
        state.controls[id] = nil
        if control ~= nil then
            control.settle("unresolved", { ok = false, reason = "SessionEnded" })
        end
        return
    end
    local zone = readZone(host.zone(session, state.zone))
    local intent = if zone ~= nil then zone.intents[seq] else nil
    if zone == nil or intent == nil then
        return
    end
    local declared = state.declared[intent.operation]
    local operation: string? = nil
    if declared ~= nil and answer.kind == "applied" then
        operation = declared.give
    elseif declared ~= nil and answer.kind == "refused" then
        operation = declared.giveBack
    end
    if operation ~= nil then
        local moved = host.apply(session, operation, intent.args, `{state.zone}/{intent.key}`, "credit")
        if not moved.ok then
            local reason: PlayerDataTypes.Reason = moved.reason or "Refused"
            if queued ~= nil then
                queued[seq] = nil
            end
            if SharedFormat.TRANSIENT[reason] then
                host.services.tasks.delay(state.limits.flushSeconds, function()
                    state.requeue(session)
                end)
                return
            end
            state.raise(
                `[playerdata] shared {state.kind}: "{operation}" refused the answer of "{intent.operation}" `
                    .. `({reason}); the intent stays in the record`
            )
            return
        end
    end
    if answer.kind == "unknown" then
        host.services.report.count("SharedUnresolved", 1)
    end
    local intents = table.clone(zone.intents)
    intents[seq] = nil
    host.setZone(session, state.zone, { writer = zone.writer, next = zone.next, intents = intents })
    if queued ~= nil then
        queued[seq] = nil
    end
    state.controls[id] = nil
    if control ~= nil then
        local status: PlayerDataTypes.PendingStatus, result: PlayerDataTypes.Result<nil> = resultOfAnswer(answer)
        control.settle(status, result)
    end
end

return answerIntent
