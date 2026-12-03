-- The hold of a stored `hold` zone, or nil when the record is not held. A zone this build cannot
-- read still holds: a hold blocks on doubt, and a `lift` order removes it.
local Kura = require("./roblox_packages/Kura")
local OrdersTypes = require("./OrdersTypes")
local asTable = Kura.internal.asTable

local function readHold(zone: unknown): OrdersTypes.Hold?
    if zone == nil then
        return nil
    end
    local fields: { [unknown]: unknown } = asTable(zone) or {}
    local order, by, note = fields.order, fields.by, fields.note
    return {
        order = if type(order) == "string" then order else "?",
        by = if type(by) == "string" then by else "?",
        note = if type(note) == "string" then note else nil,
    }
end

return readHold
