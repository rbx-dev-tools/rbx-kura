-- The server path (design 34.2): an operation of a shared kind no player's record carries, at most
-- once. Only `forgetAsync` takes it: a game writes a shared value through a player's record
-- (`applyFor`), since the public server path was removed on 2026-12-03 by the owner. Never
-- yields: it waits in the queue of its key on this server, which is lost if the server crashes
-- before it leaves. "Closing" once the server shuts down, "Limited" past `maxPending`
-- operations waiting for the key, "Invalid" for arguments a data store refuses.
local Kura = require("./roblox_packages/Kura")
local SharedTypes = require("./SharedTypes")
local queueOperation = require("./queueOperation")
local createPending = Kura.internal.createPending
local deepCopy = Kura.internal.deepCopy
local isStorable = Kura.internal.isStorable
local refusedPending = Kura.internal.refusedPending

local function applyServer(state: SharedTypes.State, sharedId: string, name: string, args: unknown): Kura.Pending<nil>
    local host = state.host
    state.keyOf(sharedId)
    local label = `{state.kind}/{sharedId}`
    local function refused(reason: Kura.Reason, detail: unknown?): Kura.Pending<nil>
        return refusedPending(label, host.services.tasks.resume, state.raise, reason, detail)
    end
    if state.closing or host.closing() then
        return refused("Closing")
    end
    local queue = state.queues[sharedId]
    if queue ~= nil and #queue.waiting >= state.limits.maxPending then
        return refused("Limited", state.limits.maxPending)
    end
    local carried: unknown = nil
    if args ~= nil then
        local storable, problem = isStorable(args, { refuseBuffers = true })
        if not storable then
            return refused("Invalid", problem)
        end
        carried = deepCopy(args)
    end
    local seq = state.nextSeq
    state.nextSeq += 1
    local seen = state.seen[sharedId]
    local control = createPending(`{label}#{seq}`, host.services.tasks.resume, state.raise)
    queueOperation(state, sharedId, {
        sent = {
            writer = state.writer,
            seq = seq,
            operation = name,
            args = carried,
            seen = if seen ~= nil then seen.version else 0,
            retry = false,
            ack = 0,
        },
        session = nil,
        control = control,
    })
    return control.pending
end

return applyServer
