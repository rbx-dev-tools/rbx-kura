-- The key of an entry in a zone: the other record of the pair, then the sequence number. An
-- outbox names its entries by their target, an inbox and the parked entries by their source, so
-- one key is one transfer of one pair: "player/u1234567890#3".
local InboxFormat = require("./InboxFormat")

local function entryKey(partner: string, seq: number): string
    return partner .. InboxFormat.KEY_SEPARATOR .. string.format("%d", seq)
end

return entryKey
