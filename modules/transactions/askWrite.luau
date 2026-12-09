-- Sets what the next write of a session is asked to do to its zone `tx`: to store a future state,
-- to resolve a transaction, or nothing. Never yields. The zone is replaced as a whole, so a
-- change of the slices made with no wait before or after this call is in the same snapshot, and
-- so in the same write.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")
local storedMemory = require("./storedMemory")

local function askWrite(
    host: Kura.Host,
    session: Kura.Session,
    prepare: TransactionTypes.Prepared?,
    resolve: { id: string, outcome: TransactionTypes.Outcome }?
)
    local held = readZone(host.zone(session, TransactionFormat.ZONE))
    local memory: TransactionTypes.Memory = {
        pending = held.pending,
        foreign = held.foreign,
        resolved = held.resolved,
        count = held.count,
        prepare = prepare,
        resolve = resolve,
    }
    host.setZone(session, TransactionFormat.ZONE, storedMemory(memory))
end

return askWrite
