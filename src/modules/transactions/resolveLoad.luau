-- Meets a prepared record (design 11.4): what a server does when it acquires a record whose key
-- holds a pending transaction, during the load and before anything is served. Yields. False
-- fails the load, and the record is given back with what its key held.
--
--   1. The abort is asked for in the decision key, FIRST. If nobody decided, the transaction is
--      aborted there before this server uses its lock on the record for anything; if somebody
--      did, the answer is that decision. Lifting the lock of an undecided transaction without
--      this write lets the transaction commit on the other side alone (Silo's flaw,
--      broken/Transfer_LiftWithoutAbort).
--   2. The record is resolved with what the key said: one write adopts the future state or
--      drops it, removes the pending state and records the outcome.
--   3. The decision key is acknowledged for this record, in the background.
--
-- A load does not finish before the resolution, so no state in between is ever served.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local decide = require("./decide")
local finishDecision = require("./finishDecision")
local readZone = require("./readZone")
local resolveInMemory = require("./resolveInMemory")

local function resolveLoad(
    state: TransactionTypes.State,
    session: TransactionTypes.Session,
    seen: { [string]: unknown }
): boolean
    local host = state.host
    local services = host.services
    local prepared = readZone(seen[TransactionFormat.ZONE]).pending
    if prepared == nil then
        return true
    end
    local decision: TransactionTypes.DecisionState? = decide(state, prepared.id, "aborted", prepared.participants)
    if decision == nil then
        services.report.count("transactions.loadUndecided", 1)
        return false
    end
    local hold: TransactionTypes.Hold = {
        session = session,
        prepared = prepared,
        sent = true,
        applying = false,
        asked = false,
    }
    state.holds[session.sessionId] = hold
    local resolved = resolveInMemory(state, hold, decision)
    if not resolved and host.save(session) == "Saved" then
        -- An acquisition adopted from an earlier try has no lease until its first saved write.
        resolved = resolveInMemory(state, hold, decision)
    end
    local outcome: TransactionTypes.SaveOutcome = if resolved then host.save(session) else "Failed"
    if state.holds[session.sessionId] == hold then
        state.holds[session.sessionId] = nil
    end
    if outcome ~= "Saved" or hold.found == nil then
        services.report.count("transactions.loadUnresolved", 1)
        return false
    end
    services.report.count("transactions.loadResolved", 1)
    services.tasks.spawn(function()
        finishDecision(state, prepared.id, { session.record }, false)
    end)
    return true
end

return resolveLoad
