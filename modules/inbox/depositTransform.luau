-- Write 3 of the transfers: the `UpdateAsync` transform that adds an entry to the inbox of a
-- record this server may not hold (design 6.3, 11.3). It records what its last run decided in
-- `seen`, returns the key info it was given, and turns an error into a cancel with a reason,
-- because a transform that throws cancels silently and is not run again. The stored value is
-- folded first (`foldClock`, A20): a deposit carries the stamp of the owner write before it.
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local decideDeposit = require("./decideDeposit")
local carryKeyInfo = Kura.internal.carryKeyInfo
local foldClock = Kura.internal.foldClock
local safeRun = Kura.internal.safeRun
local writeRecord = Kura.internal.writeRecord

type Seen = InboxTypes.DepositSeen

local function depositTransform(
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits,
    now: number,
    seen: Seen
): Kura.Transform
    return function(value: unknown, info: Kura.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
        local decision: InboxTypes.DepositDecision, record: Kura.StoredRecord? = "Corrupt", nil
        local failure = safeRun(function()
            decision, record = decideDeposit(foldClock(value, info), entry, limits, now)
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
