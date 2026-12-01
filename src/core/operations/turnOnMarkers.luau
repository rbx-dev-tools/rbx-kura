-- Registers the plug-in of the markers (requirement A26, design 31.7) when the first operation
-- that declares a marker is declared: a game that declares none keeps the zone's name free for a
-- slice. Raises on an unlocked instance, whose records several servers write (C3), and after the
-- first load, when a session already held its zones without the plug-in.
local MarkerFormat = require("./MarkerFormat")
local SessionTypes = require("../session/SessionTypes")
local createMarkersPlugin = require("./createMarkersPlugin")

local function turnOnMarkers(context: SessionTypes.Context, operation: string)
    for _, plugin in context.plugins do
        if plugin.name == MarkerFormat.PLUGIN_NAME then
            return
        end
    end
    if context.mode == "unlocked" then
        error(`the operation "{operation}" declares a marker: an unlocked instance cannot keep one (C3)`, 0)
    elseif context.loads > 0 then
        error(
            `the operation "{operation}" is the first to declare a marker, after the first load: declare it before`,
            0
        )
    end
    local register = context.registerPlugin
    if register ~= nil then
        register(createMarkersPlugin())
    end
end

return turnOnMarkers
