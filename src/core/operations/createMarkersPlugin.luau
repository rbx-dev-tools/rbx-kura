-- The plug-in of the core that owns the markers of a record (requirement A26, design 31.7). Only
-- the session that holds the record sets a marker, and none is ever removed, so a save writes
-- what memory holds, as the records plug-in does for the index.
local KuraTypes = require("../../KuraTypes")
local MarkerFormat = require("./MarkerFormat")

local function createMarkersPlugin(): KuraTypes.Plugin
    return {
        name = MarkerFormat.PLUGIN_NAME,
        zones = { MarkerFormat.ZONE },
        merge = function(_: string, _: unknown, memory: unknown, _: KuraTypes.SaveContext): unknown
            return memory
        end,
    }
end

return createMarkersPlugin
