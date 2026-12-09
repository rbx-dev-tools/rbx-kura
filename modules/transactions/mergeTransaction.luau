-- What the zone `tx` of a record becomes in a write of its owner (design 11.4, steps 1 and 3):
-- from the zone the key holds and from what the snapshot of memory asks for. Pure, never yields:
-- it runs inside write 2, as many times as the service runs the transform. Nil when the record
-- holds nothing of a transaction.
--
--   memory asks to resolve `id`:
--     the key holds an outcome for `id`           it stays: an outcome in a key never changes
--     else                                        the asked outcome is recorded
--     the key holds `id` pending                  the pending state is removed, in the same write
--   memory asks to prepare `id`:
--     the key holds an outcome for `id`           refused: a prepare that lands after the record
--                                                 resolved the transaction would be applied a
--                                                 second time (broken/Transfer_PrepareIgnoresOutcome)
--     the key holds a pending state               refused: one transaction at a time; nothing
--                                                 changes when it is this very one
--     else                                        the future state is stored beside the data
--   memory asks for nothing                       the zone is carried through untouched
--
-- A pending state the key holds and this build cannot read is put back exactly as it was, in
-- every case above, and a prepare is refused while it is there: dropping it would lift the lock
-- of a transaction without its abort (broken/Transfer_LiftWithoutAbort).
--
-- The data of the same write is the snapshot of the slices: the module applies the steps in
-- memory and asks to resolve as applied with no wait between the two, so the future state enters
-- `data` in the write that removes it from the zone and records the outcome.
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")
local storedOutcomes = require("./storedOutcomes")
local storedPrepared = require("./storedPrepared")

local function mergeTransaction(stored: unknown, memory: unknown, kept: number): TransactionTypes.Zone?
    local key, asked = readZone(stored), readZone(memory)
    local pending, foreign = key.pending, key.foreign
    local resolved = table.clone(key.resolved)
    local count = key.count
    local resolve, prepare = asked.resolve, asked.prepare
    if resolve ~= nil then
        if resolved[resolve.id] == nil then
            count += 1
            resolved[resolve.id] = { outcome = resolve.outcome, n = count }
        end
        if pending ~= nil and pending.id == resolve.id then
            pending = nil
        end
    elseif prepare ~= nil and pending == nil and foreign == nil and resolved[prepare.id] == nil then
        pending = prepare
    end

    -- The oldest outcomes go first.
    local held = 0
    for _ in resolved do
        held += 1
    end
    while held > kept do
        local oldest: string? = nil
        for id, recorded in resolved do
            if oldest == nil or recorded.n < resolved[oldest].n then
                oldest = id
            end
        end
        if oldest == nil then
            break
        end
        resolved[oldest] = nil
        held -= 1
    end
    -- A pending state that could not be read is put back as it was. One that was read is stored
    -- with the bytes of its arguments as buffers (`storedPrepared`), which `readPrepared` turns back.
    local carried: unknown = if pending ~= nil then storedPrepared(pending) else foreign
    if carried == nil and held == 0 then
        return nil
    end
    -- The count is not stored: the outcome just recorded is the highest `n`, and is kept.
    return { pending = carried, resolved = storedOutcomes(resolved) }
end

return mergeTransaction
