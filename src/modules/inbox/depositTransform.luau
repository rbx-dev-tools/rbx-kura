-- Write 3 of the transfers: the `UpdateAsync` transform that adds an entry to the inbox of a
-- record this server may not hold (design 6.3, 11.3). It records what its last run decided in
-- `seen`, returns the key info it was given, and turns an error into a cancel with a reason,
-- because a transform that throws cancels silently and is not run again.
local InboxTypes = require("./InboxTypes")
local RecordTypes = require("../../core/record/RecordTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local attempt = require("../../libraries/attempt")
local carryKeyInfo = require("../../core/record/carryKeyInfo")
local decideDeposit = require("./decideDeposit")
local writeRecord = require("../../core/record/writeRecord")

export type Seen = {
    -- What the last run decided. Nil when the transform never ran.
    decision: InboxTypes.DepositDecision?,
    -- The error of a run that threw.
    problem: string?,
}

local function depositTransform(
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits,
    written: RecordTypes.Written,
    seen: Seen
): ServiceTypes.Transform
    return function(value: unknown, info: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
        local decision: InboxTypes.DepositDecision, record: RecordTypes.Record? = "Corrupt", nil
        seen.problem = attempt(function()
            decision, record = decideDeposit(value, entry, limits, written)
        end)
        seen.decision = decision
        if record == nil or seen.problem ~= nil then
            return nil, nil, nil
        end
        local userIds, metadata = carryKeyInfo(info, nil)
        return writeRecord(record), userIds, metadata
    end
end

return depositTransform
