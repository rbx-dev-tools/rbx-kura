-- Clears one orphan transaction (requirement T6, design 11.4): a decision key some participant
-- never acknowledged, because its coordinator died or a record was not loaded since. Yields.
--
-- Each participant not yet acknowledged is taken through a short session, by the normal load of
-- a host this module is registered on: that load resolves the record as any load does (the
-- abort first, then the decision the key holds). A record that then holds no pending state for
-- the transaction is acknowledged, and so is an erased record. A record that cannot be taken, a
-- live server holds it, is left to that server and the key stays for a later sweep. The key is
-- removed only when every participant is acknowledged.
--
-- Each call to the decision store is tried again after a wait when it raises (`callSweep`): an
-- acknowledgement that landed with an error for its answer would otherwise leave the key for a
-- later sweep, with every participant acknowledged in it.
--
-- Returns what became of the key: removed, left, or absent when it held no decision.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local acknowledgeTransform = require("./acknowledgeTransform")
local callSweep = require("./callSweep")
local readDecision = require("./readDecision")
local readZone = require("./readZone")

local function sweepTransaction(ports: TransactionTypes.SweepPorts, id: string): TransactionTypes.SweepResult
    local decision: TransactionTypes.Decision? = nil
    local read = callSweep(ports, function()
        decision = readDecision(ports.decisions.read(id))
    end)
    if not read then
        return "left"
    elseif decision == nil then
        return "absent"
    end
    local clean: { string } = {}
    for _, record in decision.participants do
        if not decision.acknowledged[record] then
            local session, reason = ports.open(record)
            if session ~= nil then
                -- Clean means the session itself shows no pending state for this transaction: a
                -- load is believed about nothing else.
                local zone = readZone(ports.zone(session, TransactionFormat.ZONE))
                local pending = zone.pending
                if zone.foreign == nil and (pending == nil or pending.id ~= id) then
                    table.insert(clean, record)
                end
                ports.close(session)
            elseif reason == "Erased" then
                table.insert(clean, record)
            end
        end
    end
    -- The loads above acknowledge what they resolve: the key may be gone by now, removed by the
    -- one that completed the set.
    local complete, gone = false, false
    local reached = callSweep(ports, function()
        local seen, absent = false, false
        ports.decisions.update(id, function(stored: unknown): unknown
            local value, done = acknowledgeTransform(stored, clean)
            seen, absent = done, value == nil
            return value
        end)
        complete, gone = seen, absent
    end)
    if reached and gone then
        return "removed"
    elseif not reached or not complete then
        return "left"
    end
    local removed = callSweep(ports, function()
        ports.decisions.remove(id)
    end)
    return if removed then "removed" else "left"
end

return sweepTransaction
