-- Whether a change from this origin must happen whatever the `allow` hooks answer (requirement
-- A14, design 33.1): a credit completes a transfer another record already debited, a receipt
-- grant a purchase already paid, and an order is what support decided. The hooks are still asked,
-- with `mandatory = true`, so a game's logs see every change, and their answer is ignored.
local KuraTypes = require("../../KuraTypes")

local function isMandatory(origin: KuraTypes.Origin): boolean
    return origin == "credit" or origin == "receipt" or origin == "order"
end

return isMandatory
