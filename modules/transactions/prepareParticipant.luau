-- Phase 1 for one participant (design 11.4, step 1): asks the next write of its session to store
-- the future state beside the data, sends that write now, and says whether the key then holds
-- it. Yields. Anything but a saved write that carries the prepare is a refusal: the coordinator
-- then asks for the abort. Each phase of a participant is a `transaction` event of the log (X7).
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local askWrite = require("./askWrite")
local isServing = require("./isServing")
local readZone = require("./readZone")

local function prepareParticipant(state: TransactionTypes.State, hold: TransactionTypes.Hold): boolean
    local host, session = state.host, hold.session
    if not isServing(state, session) then
        return false
    end
    hold.phase = "prepared"
    askWrite(state, session, hold.prepared, nil)
    if host.saveAsync(session) ~= "Saved" then
        return false
    end
    -- What that write left in the key: `settleSave` made memory follow it before `save` returned.
    local pending = readZone(host.zone(session, TransactionFormat.ZONE)).pending
    host.log("transaction", session, {
        outcome = if pending ~= nil and pending.id == hold.prepared.id then "Prepared" else "NotPrepared",
        transaction = hold.prepared.id,
    })
    return pending ~= nil and pending.id == hold.prepared.id
end

return prepareParticipant
