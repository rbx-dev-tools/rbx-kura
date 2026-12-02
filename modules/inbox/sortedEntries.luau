-- The deliveries of a zone in the order they are handled: by partner record, then by sequence
-- number. The partner of an outbox entry is its target, of an inbox entry its source. One fixed
-- order, so the same record gives the same run on every server and under every seed.
local InboxTypes = require("./InboxTypes")

local function sortedEntries(deliveries: { [string]: InboxTypes.Delivery }, outgoing: boolean): { InboxTypes.Delivery }
    local entries: { InboxTypes.Delivery } = {}
    for _, delivery in deliveries do
        table.insert(entries, delivery)
    end
    table.sort(entries, function(a: InboxTypes.Delivery, b: InboxTypes.Delivery): boolean
        local partnerA = if outgoing then a.to else a.from
        local partnerB = if outgoing then b.to else b.from
        if partnerA ~= partnerB then
            return partnerA < partnerB
        end
        return a.seq < b.seq
    end)
    return entries
end

return sortedEntries
