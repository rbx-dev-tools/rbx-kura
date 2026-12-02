-- The `ack` of a player's writer from a snapshot of its zone known to be in the key (design 34.4):
-- every intent below the lowest one the snapshot still holds was answered for good.
local SharedTypes = require("./SharedTypes")

local function ackOf(zone: SharedTypes.Zone): number
    local lowest = zone.next
    for seq in zone.intents do
        local number = tonumber(seq)
        if number ~= nil and number < lowest then
            lowest = number
        end
    end
    return lowest - 1
end

return ackOf
