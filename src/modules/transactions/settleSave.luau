-- After a write 2 of a session that was `Saved`: works out what the key now holds in the zone
-- `tx`, from the zone the transform saw and the snapshot it carried, and makes memory follow
-- (design 11.4, step 4). This is the one place a hold ends with an outcome: **what a transaction
-- did to a record is read from what a saved write of that record found or recorded, never from
-- the decision key** (broken/Transfer_ReportFromMarker).
--
-- The merge is run again here on the same two values. When the write had landed already and the
-- transform saw its own result, the merge of that result with the same snapshot is that result.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local finishDecision = require("./finishDecision")
local isServing = require("./isServing")
local mergeTransaction = require("./mergeTransaction")
local readZone = require("./readZone")
local resolveInMemory = require("./resolveInMemory")

local function settleSave(
    state: TransactionTypes.State,
    session: TransactionTypes.Session,
    outcome: TransactionTypes.SaveOutcome,
    seen: { [string]: unknown },
    save: TransactionTypes.SaveContext
)
    if outcome ~= "Saved" then
        return
    end
    local host, zone = state.host, TransactionFormat.ZONE
    local key = readZone(mergeTransaction(seen[zone], save.memory[zone], state.limits.outcomesKept))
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
            resolved = key.resolved,
            count = key.count,
            prepare = prepare,
            resolve = resolve,
        }
        host.setZone(session, zone, memory)
    end

    local hold = state.holds[session.sessionId]
    if hold == nil then
        return
    end
    local id = hold.prepared.id
    local recorded = key.resolved[id]
    local run = hold.run
    if recorded ~= nil then
        if hold.asked and hold.decided == "committed" and recorded.outcome ~= "applied" then
            -- The steps went into the data of a write whose key says the transaction was aborted.
            host.services.report.count("transactions.conflict", 1)
            state.raise(`transactions: {session.record} applied {id}, which its key holds as aborted`)
        end
        hold.found = recorded.outcome
        state.holds[session.sessionId] = nil
        if run ~= nil and run.finished then
            -- The coordinator already acknowledged what it had: this record goes on its own.
            host.services.tasks.spawn(function()
                finishDecision(state, id, { session.record }, false)
            end)
        end
    elseif run ~= nil and hold.decided ~= nil and not hold.asked and isServing(state, session) then
        -- The decision is known and could not be applied before: the lease is open again now.
        if resolveInMemory(state, hold, hold.decided) then
            host.services.tasks.spawn(function()
                host.save(session)
            end)
        end
    end
end

return settleSave
