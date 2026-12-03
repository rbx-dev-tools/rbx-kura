-- The sequence numbers of a zone (`sent`, `applied`), by partner record: one number per pair.
-- A new table every time, so the caller may change it before it stores it.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function readCounters(zone: unknown): { [string]: number }
    local counters: { [string]: number } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for partner, seq in stored do
        if type(partner) == "string" and type(seq) == "number" then
            counters[partner] = seq
        end
    end
    return counters
end

return readCounters
