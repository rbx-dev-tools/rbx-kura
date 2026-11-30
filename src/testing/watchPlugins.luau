-- An instance that also records the plug-ins registered on it, for the spec of a module: the
-- spec then calls a plug-in the way the core does, at the point it wants to prove.
local PlayerDataTypes = require("../PlayerDataTypes")

local function watchPlugins(
    playerData: PlayerDataTypes.PlayerData
): (PlayerDataTypes.PlayerData, { PlayerDataTypes.Plugin })
    local plugins: { PlayerDataTypes.Plugin } = {}
    local host = table.clone(playerData.host)
    local register = host.register
    host.register = function(plugin: PlayerDataTypes.Plugin)
        table.insert(plugins, plugin)
        register(plugin)
    end
    local watched = table.clone(playerData)
    watched.host = host
    return watched, plugins
end

return watchPlugins
