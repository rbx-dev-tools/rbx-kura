-- An instance that also records the plug-ins registered on it, for the spec of a module: the
-- spec then calls a plug-in the way the core does, at the point it wants to prove.
local KuraTypes = require("../KuraTypes")
local attachHost = require("../core/store/attachHost")
local hostOf = require("../core/store/hostOf")

local function watchPlugins(store: KuraTypes.Store): (KuraTypes.Store, { KuraTypes.Plugin })
    local plugins: { KuraTypes.Plugin } = {}
    local host = table.clone(hostOf(store))
    local register = host.register
    host.register = function(plugin: KuraTypes.Plugin)
        table.insert(plugins, plugin)
        register(plugin)
    end
    local watched = table.clone(store)
    attachHost(watched, host)
    return watched, plugins
end

return watchPlugins
