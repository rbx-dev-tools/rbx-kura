-- The passes whose permanent good a record was granted, from its zone `passes` as stored: pass id
-- (as text) -> true. Anything else in the zone is left out. Always a new table.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.plugin.asTable

local function readPasses(zone: unknown): { [string]: boolean }
    local granted: { [string]: boolean } = {}
    local fields: { [unknown]: unknown } = asTable(zone) or {}
    for passId, given in fields do
        if type(passId) == "string" and given == true then
            granted[passId] = true
        end
    end
    return granted
end

return readPasses
