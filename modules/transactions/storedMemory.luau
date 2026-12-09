-- The zone `tx` of a session in memory, as `host.setZone` is given it: the outcomes and the
-- pending state in the form the key stores them (`storedOutcomes`, `storedPrepared`), for
-- `readZone` reads one form only, and a zone starts in memory as the key held it at the load. The
-- fields only memory has (`foreign`, `prepare`, `resolve`) are kept; the count is not, as in the
-- key. Pure.
local TransactionTypes = require("./TransactionTypes")
local storedOutcomes = require("./storedOutcomes")
local storedPrepared = require("./storedPrepared")

local function storedMemory(memory: TransactionTypes.Memory): unknown
    local pending, prepare = memory.pending, memory.prepare
    return {
        pending = if pending ~= nil then storedPrepared(pending) else nil,
        foreign = memory.foreign,
        resolved = storedOutcomes(memory.resolved),
        prepare = if prepare ~= nil then storedPrepared(prepare) else nil,
        resolve = memory.resolve,
    }
end

return storedMemory
