-- The entries of the zone `ground` this build can read, by item id. What it cannot read is left
-- out, and stays in the record.
local DropTypes = require("./DropTypes")
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function readGround(zone: unknown): { [string]: DropTypes.Grounded }
    local grounded: { [string]: DropTypes.Grounded } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for item, value in stored do
        local fields = asTable(value)
        local kind = if fields ~= nil then fields.kind else nil
        if type(item) == "string" and fields ~= nil and type(kind) == "string" then
            grounded[item] = { kind = kind, args = fields.args }
        end
    end
    return grounded
end

return readGround
