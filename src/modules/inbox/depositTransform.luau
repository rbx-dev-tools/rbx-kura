-- Write 3 of the transfers: the `UpdateAsync` transform that adds an entry to the inbox of a
-- record this server may not hold (design 6.3, 11.3). It records what its last run decided in
-- `seen`, returns the key info it was given, and turns an error into a cancel with a reason,
-- because a transform that throws cancels silently and is not run again. The stored value is
-- folded first (`foldClock`, A20): a deposit carries the stamp of the owner write before it.
local InboxTypes = require("./InboxTypes")
local RecordTypes = require("../../core/record/RecordTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local carryKeyInfo = require("../../core/record/carryKeyInfo")
local decideDeposit = require("./decideDeposit")
local foldClock = require("../../core/record/foldClock")
local safeRun = require("../../libraries/safeRun")
local writeRecord = require("../../core/record/writeRecord")

type Seen = InboxTypes.DepositSeen

local function depositTransform(
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits,
    written: RecordTypes.Written,
    seen: Seen
): ServiceTypes.Transform
    return function(value: unknown, info: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
        local decision: InboxTypes.DepositDecision, record: RecordTypes.Record? = "Corrupt", nil
        local failure = safeRun(function()
            decision, record = decideDeposit(foldClock(value, info), entry, limits, written)
        end)
        seen.problem = if failure ~= nil then failure.traceback else nil
        seen.decision = decision
        if record == nil or seen.problem ~= nil then
            return nil, nil, nil
        end
        local userIds, metadata = carryKeyInfo(info, nil)
        return writeRecord(record), userIds, metadata
    end
end

return depositTransform
