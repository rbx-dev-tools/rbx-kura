-- The intents of a giver's record as its zone holds them, narrowed from what was stored: an entry
-- of another shape is skipped. A new table, which the caller may change and set as the zone.
local GiftTypes = require("./GiftTypes")
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function readIntents(zone: unknown): { [string]: GiftTypes.Intent }
    local intents: { [string]: GiftTypes.Intent } = {}
    local stored = asTable(zone)
    if stored == nil then
        return intents
    end
    for product, value in stored do
        local fields = asTable(value)
        local to = fields and fields.to
        if type(product) == "string" and (type(to) == "number" or type(to) == "string") then
            intents[product] = { to = to }
        end
    end
    return intents
end

return readIntents
