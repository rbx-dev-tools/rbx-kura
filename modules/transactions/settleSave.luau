-- After a write 2 of a session that was `Saved`: works out what the key now holds in the zone
-- `tx`, and makes memory follow (design 11.4, step 4). This is the one place a hold ends with an
-- outcome: **what a transaction did to a record is read from what a saved write of that record
-- found or recorded, never from the decision key** (broken/Transfer_ReportFromMarker).
--
-- What the key holds depends on whether this call wrote (`save.written`):
--   it wrote          the merge of the zone its transform saw with the snapshot it carried, run
--                     again here on the same two values
--   it did not write  the zone its transform saw, and nothing else. The core answers `Saved`
--                     without writing when the key already held this revision or a release of
--                     this session: the snapshot of this call is in no key because of it, so an
--                     outcome it asked for is not one the key holds.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local finishDecision = require("./finishDecision")
local isServing = require("./isServing")
local mergeTransaction = require("./mergeTransaction")
local readZone = require("./readZone")
local resolveInMemory = require("./resolveInMemory")
local storedMemory = require("./storedMemory")

local function settleSave(
    state: TransactionTypes.State,
    member: TransactionTypes.Member,
    session: Kura.Session,
    outcome: Kura.SaveOutcome,
    seen: { [string]: unknown },
    save: Kura.SaveContext
)
    if outcome ~= "Saved" then
        return
    end
    local host, zone = member.host, TransactionFormat.ZONE
    local held: unknown = seen[zone]
    if save.written then
        held = mergeTransaction(held, save.memory[zone], state.limits.outcomesKept)
    end
    local key = readZone(held)
    local pending = key.pending
    if host.isHeld(session) then
        -- Memory holds what the key holds, and what is still to ask: an ask the key now carries
        -- the effect of is dropped, one made since the snapshot stays.
        local live = readZone(host.zone(session, zone))
        local prepare, resolve = live.prepare, live.resolve
        if prepare ~= nil and ((pending ~= nil and pending.id == prepare.id) or key.resolved[prepare.id] ~= nil) then
            prepare = nil
        end
        if resolve ~= nil and key.resolved[resolve.id] ~= nil then
            resolve = nil
        end
        local memory: TransactionTypes.Memory = {
            pending = pending,
            foreign = key.foreign,
            resolved = key.resolved,
            count = key.count,
            prepare = prepare,
            resolve = resolve,
        }
        host.setZone(session, zone, storedMemory(memory))
    end

    local hold = state.holds[session.sessionId]
    if hold == nil or hold.member ~= member then
        return
    end
    local id = hold.prepared.id
    local recorded = key.resolved[id]
    local run = hold.run
    if recorded ~= nil then
        if hold.phase == "asked" and hold.decision == "committed" and recorded.outcome ~= "applied" then
            -- The steps went into the data of a write whose key says the transaction was aborted.
            host.services.report.count("transactions.conflict", 1)
            state.raise(`transactions: {session.record} applied {id}, which its key holds as aborted`)
        end
        hold.phase, hold.found = "resolved", recorded.outcome
        state.holds[session.sessionId] = nil
        host.log("transaction", session, {
            outcome = if recorded.outcome == "applied" then "ResolvedApplied" else "ResolvedAborted",
            transaction = hold.prepared.id,
        })
        if run ~= nil and run.finished then
            -- The coordinator already acknowledged what it had: this record goes on its own.
            host.services.tasks.spawn(function()
                finishDecision(state, id, { hold.name }, false)
            end)
        end
    elseif run ~= nil and hold.phase == "decided" and isServing(host, session) then
        -- The decision is known and could not be applied before: the lease is open again now.
        local decision: TransactionTypes.DecisionState? = hold.decision
        if decision ~= nil and resolveInMemory(hold, decision) then
            host.services.tasks.spawn(function()
                host.saveAsync(session)
            end)
        end
    end
end

return settleSave
