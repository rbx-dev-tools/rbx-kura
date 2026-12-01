-- The markers a record keeps (requirement A26, design 31.7), read from the zone as it was loaded:
-- each name with the time it was set, in seconds on the server's clock. Whatever is not such an
-- entry is left out, so a zone written by a newer build never raises here.
local asTable = require("../../libraries/asTable")

local function readMarkers(zone: unknown): { [string]: number }
    local markers: { [string]: number } = {}
    local entries: { [unknown]: unknown } = asTable(zone) or {}
    for name, at in entries do
        if type(name) == "string" and type(at) == "number" then
            markers[name] = at
        end
    end
    return markers
end

return readMarkers
