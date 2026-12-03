-- The answer of ProcessReceipt, in the terms of a handler bound with `BindReceiptHandler`:
-- `PurchaseGranted` is `Processed` there (section 0 of the requirements).
local Kura = require("./roblox_packages/Kura")
local ReceiptTypes = require("./ReceiptTypes")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function decisionOf(answer: ReceiptTypes.Answer): ReceiptTypes.Decision
    if answer == "PurchaseGranted" then
        return "Processed"
    elseif answer == "NotProcessedYet" then
        return "NotProcessedYet"
    end
    return exhaustiveMatch(answer)
end

return decisionOf
