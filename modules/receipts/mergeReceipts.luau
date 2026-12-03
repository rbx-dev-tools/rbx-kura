-- What the receipts zone becomes in a write 2 (design 11.2): the stored receipts and those of
-- memory together, trimmed to the most recent. Pure, never yields.
--
-- The zone is an owner zone, so memory already holds everything the key does, less what it
-- trimmed. The union costs nothing then, and it means a write can never remove a receipt the key
-- holds: a session with no receipts in memory (a snapshot that could not be taken) carries the
-- stored ones through.
--
-- Returns nil for no receipt at all, so a record that never saw a purchase has no zone.
local Kura = require("./roblox_packages/Kura")
local keepNewest = Kura.internal.keepNewest
local readNumbers = Kura.internal.readNumbers

local function mergeReceipts(stored: unknown, memory: unknown, kept: number): { [string]: number }?
    local merged = readNumbers(stored)
    for purchaseId, order in readNumbers(memory) do
        merged[purchaseId] = order
    end
    if next(merged) == nil then
        return nil
    end
    return keepNewest(merged, kept)
end

return mergeReceipts
