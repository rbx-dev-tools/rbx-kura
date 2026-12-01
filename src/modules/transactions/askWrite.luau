-- Sets what the next write of a session is asked to do to its zone `tx`: to store a future state,
-- to resolve a transaction, or nothing. Never yields. The zone is replaced as a whole, so a
-- change of the slices made with no wait before or after this call is in the same snapshot, and
-- so in the same write.
local PlayerDataTypes = require("../../PlayerDataTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")

local function askWrite(
    state: TransactionTypes.State,
    session: PlayerDataTypes.Session,
    prepare: TransactionTypes.Prepared?,
    resolve: { id: string, outcome: TransactionTypes.Outcome }?
)
    local held = readZone(state.host.zone(session, TransactionFormat.ZONE))
    local memory: TransactionTypes.Memory = {
        pending = held.pending,
        foreign = held.foreign,
        resolved = held.resolved,
        count = held.count,
        prepare = prepare,
        resolve = resolve,
    }
    state.host.setZone(session, TransactionFormat.ZONE, memory)
end

return askWrite
