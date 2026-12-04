-- Reports one problem of a transaction once per record it concerns (X8), each through the host of
-- the instance that holds that record, so each comes with its own store and key on the signal of
-- that instance.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")

local function reportHolds(holds: { TransactionTypes.Hold }, id: string, kind: Kura.ProblemKind, detail: string)
    for _, hold in holds do
        hold.member.host.problem(kind, hold.session.id, detail, id)
    end
end

return reportHolds
