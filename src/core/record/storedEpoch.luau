-- The epoch a stored value names in its owner: 0 for an absent key, and for a value that is not a
-- record (a load refuses it anyway). Write 1 is decided on a fresh read and carries this epoch
-- (`AcquireInput.basis`): it takes the record only in that epoch (design 6.1).
local readRecord = require("./readRecord")

local function storedEpoch(value: unknown): number
    if value == nil then
        return 0
    end
    local record = readRecord(value)
    return if record ~= nil then record.meta.owner.epoch else 0
end

return storedEpoch
