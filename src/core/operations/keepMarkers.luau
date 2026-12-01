-- Sets the markers a change applied into the zones of its record (requirement A26, design 31.7),
-- each with the time it was first set. The zone is replaced, never changed in place, so the
-- snapshot a save took keeps what it saw; the next save writes it.
local MarkerFormat = require("./MarkerFormat")
local readMarkers = require("./readMarkers")

local function keepMarkers(zones: { [string]: unknown }, marked: { [string]: boolean }, now: number)
    if next(marked) == nil then
        return
    end
    local markers = readMarkers(zones[MarkerFormat.ZONE])
    for name in marked do
        markers[name] = markers[name] or now
    end
    zones[MarkerFormat.ZONE] = markers
end

return keepMarkers
