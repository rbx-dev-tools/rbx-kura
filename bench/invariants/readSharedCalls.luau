-- The operations of the game on its shared values, in call order, from the events `useShared`
-- records: the call is the event that says the library accepted it (`bankDeposit`, or `shared` with
-- the operation), the return the first `sharedEnd` of the same move id, with its result. An
-- operation that never settled has no return. The players a tool erased are left out, as in
-- `checkShared`.
local SharedAnswerTypes = require("./SharedAnswerTypes")
local SimTypes = require("../sim/SimTypes")

-- The operation an event says the library accepted: a deposit, or what the event `shared` names.
local function kindOf(event: SimTypes.Event): SharedAnswerTypes.SharedKind?
    local detail = event.detail
    if event.kind == "bankDeposit" then
        return "deposit"
    elseif event.kind ~= "shared" then
        return nil
    elseif detail == "withdraw" then
        return "withdraw"
    elseif detail == "join" then
        return "join"
    elseif detail == "leave" then
        return "leave"
    elseif detail == "hatch" then
        return "hatch"
    end
    return nil
end

local function readSharedCalls(
    events: { SimTypes.Event },
    erasedAt: { [number]: number }
): { SharedAnswerTypes.SharedCall }
    local calls: { SharedAnswerTypes.SharedCall } = {}
    local byId: { [string]: SharedAnswerTypes.SharedCall } = {}
    for _, event in events do
        local id, user = event.id, event.user
        if id == nil or user == nil or erasedAt[user] ~= nil then
            continue
        end
        local kind: SharedAnswerTypes.SharedKind? = kindOf(event)
        if event.kind == "sharedEnd" then
            local call = byId[id]
            if call ~= nil and call.ret == nil then
                call.ret, call.retAt, call.result = event.seq, event.t, event.result
            end
        end
        if kind ~= nil then
            local call: SharedAnswerTypes.SharedCall = {
                id = id,
                kind = kind,
                user = user,
                amount = event.amount or 1,
                call = event.seq,
                callAt = event.t,
                ret = nil,
                retAt = nil,
                result = nil,
            }
            table.insert(calls, call)
            byId[id] = call
        end
    end
    return calls
end

return readSharedCalls
