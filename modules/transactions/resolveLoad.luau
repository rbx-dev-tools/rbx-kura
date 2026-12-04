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
-- A load does not finish before the resolution, so no state in between is ever served. A pending
-- state this build cannot read fails the load at once and stays in the key as it is: nothing here
-- can tell which transaction it belongs to, so nothing here may lift it.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local decide = require("./decide")
local finishDecision = require("./finishDecision")
local readZone = require("./readZone")
local resolveInMemory = require("./resolveInMemory")
local undecidedProblem = require("./undecidedProblem")

local function resolveLoad(
    state: TransactionTypes.State,
    member: TransactionTypes.Member,
    session: Kura.Session,
    seen: { [string]: unknown }
): boolean
    local host = member.host
    local services = host.services
    local stored = readZone(seen[TransactionFormat.ZONE])
    local prepared = stored.pending
    if stored.foreign ~= nil then
        services.report.count("transactions.loadUnreadable", 1)
        host.problem(
            "TradeUnreadable",
            session.id,
            `{session.record} holds a pending transaction this build cannot read; the load is refused`,
            nil
        )
        return false
    elseif prepared == nil then
        return true
    end
    -- The record's name as a participant of this group (design 36.4). A pending state that does
    -- not list it was written by another group, or before this instance joined or left one: its
    -- decision is in a store this group may not reach, and asking this group's store for the abort
    -- could lift one side of a committed trade (design 36.6). It stays as the key holds it.
    local name = member.prefix .. session.record
    if table.find(prepared.participants, name) == nil then
        services.report.count("transactions.loadForeign", 1)
        host.problem(
            "TradeUnreadable",
            session.id,
            `{session.record} holds the pending transaction {prepared.id} of another group of instances; `
                .. "the load is refused",
            prepared.id
        )
        return false
    end
    local answer: TransactionTypes.Answer? = decide(state, prepared.id, "aborted", prepared.participants)
    -- A decision key this build cannot read, or one that holds another transaction's decision,
    -- fails the load as an unreachable one does: written over or adopted, it could turn a commit
    -- into an abort, or apply steps by another transaction's outcome.
    local decision: TransactionTypes.DecisionState? = if answer == "committed"
        then "committed"
        elseif answer == "aborted" then "aborted"
        else nil
    if decision == nil then
        services.report.count("transactions.loadUndecided", 1)
        if answer ~= nil then
            -- A store that cannot be reached is the load's own refusal (`Unresolved`), tried again
            -- at the next load; a key this build cannot read needs a person.
            local undecided = undecidedProblem(prepared.id, answer)
            host.problem(undecided.kind, session.id, `{undecided.detail}; the load is refused`, prepared.id)
        end
        return false
    end
    local hold: TransactionTypes.Hold = {
        member = member,
        name = name,
        session = session,
        prepared = prepared,
        phase = "prepared",
    }
    state.holds[session.sessionId] = hold
    local resolved = resolveInMemory(hold, decision)
    if not resolved and host.saveAsync(session) == "Saved" and host.isHeld(session) then
        -- An acquisition adopted from an earlier try has no lease until its first saved write.
        -- That save may have answered without this session holding the record any more.
        resolved = resolveInMemory(hold, decision)
    end
    local outcome: Kura.SaveOutcome = if resolved then host.saveAsync(session) else "Failed"
    if state.holds[session.sessionId] == hold then
        state.holds[session.sessionId] = nil
    end
    if outcome ~= "Saved" or hold.found == nil then
        services.report.count("transactions.loadUnresolved", 1)
        return false
    end
    services.report.count("transactions.loadResolved", 1)
    services.tasks.spawn(function()
        finishDecision(state, prepared.id, { name }, false)
    end)
    return true
end

return resolveLoad
