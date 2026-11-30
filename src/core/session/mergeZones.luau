-- What the zones of a record become in a write of its owner (design 4.2, 11.1): each zone a
-- plug-in owns is what that plug-in makes of the stored zone and of the snapshot of memory, and
-- every other zone is carried through as the key held it, so a server that does not load a module
-- never destroys that module's data. Pure, never yields: it runs inside write 2, as many times as
-- the service runs the transform.
--
-- The save never takes a zone from live memory: it reads the snapshot taken when the call left.
local PlayerDataTypes = require("../../PlayerDataTypes")

local function mergeZones(
    plugins: { PlayerDataTypes.Plugin },
    save: PlayerDataTypes.SaveContext,
    stored: { [string]: unknown }
): { [string]: unknown }
    local zones = table.clone(stored)
    for _, plugin in plugins do
        local merge = plugin.merge
        if merge ~= nil then
            for _, zone in plugin.zones do
                zones[zone] = merge(zone, stored[zone], save.memory[zone], save)
            end
        end
    end
    return zones
end

return mergeZones
