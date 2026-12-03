-- The player path (design 34.5, step 1): an operation of a shared kind made from a player's
-- record, exactly once across crashes. Never yields. In one change of memory, `take` runs on the
-- record (a move of value out of it) and the intent joins the zone of the kind with the next
-- sequence number; a save is asked for at once, and the intent leaves for its key only once a
-- save that carried it is `Saved`.
--
-- Refused at once, nothing changed: "NotLoaded", "NotConfirmed" (an operation with `take` while
-- value may not leave), "Closing", "Limited" (`maxIntents` waiting), "Invalid" (arguments a data
-- store refuses), what `take` answered, or, for an operation that only gives, what the
-- game's `allow` hooks answer about `give`.
local Kura = require("./roblox_packages/Kura")
local SharedTypes = require("./SharedTypes")
local askSave = require("./askSave")
local readZone = require("./readZone")
local createPending = Kura.internal.createPending
local deepCopy = Kura.internal.deepCopy
local isStorable = Kura.internal.isStorable
local refusedPending = Kura.internal.refusedPending

local function applyFor(
    state: SharedTypes.State,
    id: Kura.Id,
    sharedId: string,
    name: string,
    args: unknown
): Kura.Pending<nil>
    local host = state.host
    local declared = state.declared[name]
    state.keyOf(sharedId)
    local record = host.recordOf(id)
    local label = `{record}>{state.kind}/{sharedId}`
    local function refused(reason: Kura.Reason, detail: unknown?): Kura.Pending<nil>
        return refusedPending(label, host.services.tasks.resume, state.raise, reason, detail)
    end
    local session = host.sessionOf(record)
    if session == nil then
        return refused("NotLoaded")
    elseif state.closing or host.closing() then
        return refused("Closing")
    elseif declared.take ~= nil and not host.canMoveValue(session) then
        return refused("NotConfirmed")
    end
    local zone: SharedTypes.Zone = readZone(host.zone(session, state.zone))
        or { writer = state.newWriter(), next = 1, intents = {} }
    local waiting = 0
    for _ in zone.intents do
        waiting += 1
    end
    if waiting >= state.limits.maxIntents then
        return refused("Limited", state.limits.maxIntents)
    end
    local carried: unknown = nil
    if args ~= nil then
        local storable, problem = isStorable(args, { refuseBuffers = true })
        if not storable then
            return refused("Invalid", problem)
        end
        carried = deepCopy(args)
    end
    local give = declared.give
    if declared.take == nil and give ~= nil then
        -- What only gives to the player applies nothing now, and the give cannot be refused later.
        local closed: Kura.Reason? = host.allow(session, give, `{state.zone}/{sharedId}`)
        if closed ~= nil then
            return refused(closed)
        end
    end
    if declared.take ~= nil then
        local moved = host.apply(session, declared.take, carried, `{state.zone}/{sharedId}`, "debit")
        if not moved.ok then
            return refused(moved.reason or "Refused", moved.detail)
        end
    end
    local seq = zone.next
    local seen = state.seen[sharedId]
    local intents = table.clone(zone.intents)
    intents[tostring(seq)] = {
        key = sharedId,
        operation = name,
        args = carried,
        seen = if seen ~= nil then seen.version else 0,
    }
    host.setZone(session, state.zone, { writer = zone.writer, next = seq + 1, intents = intents })
    local control = createPending(`{label}#{seq}`, host.services.tasks.resume, state.raise)
    state.controls[`{session.sessionId}#{seq}`] = control
    askSave(state, session)
    return control.pending
end

return applyFor
