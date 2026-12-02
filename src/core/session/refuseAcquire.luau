-- What write 1 saw when it refuses a record (design 6.1, 18.2): the reason, and nothing written.
-- The same for every mode.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")

local function refuseAcquire(reason: KuraTypes.Reason, detail: string?): SessionTypes.AcquireSeen
    return { outcome = "Refused", reason = reason, detail = detail, adopted = false, epoch = 0 }
end

return refuseAcquire
