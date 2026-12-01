-- Lets every plug-in resolve a load (design 11.1): after write 1 and before `loaded`, each is
-- given the session and the zones the record held, in the order the plug-ins registered. A
-- plug-in may yield here; the session holds its record meanwhile and renews its lease. Returns
-- false when one of them refuses the load, or throws: the caller then gives the record back.
local SessionTypes = require("./SessionTypes")

local safeCall = require("../../libraries/safeCall")
local function resolvePlugins(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    seen: { [string]: unknown }
): boolean
    for _, plugin in table.clone(context.plugins) do
        local resolve = plugin.resolveOnLoad
        if resolve ~= nil then
            local failure, accepted = safeCall(resolve, session.handle, seen)
            if failure ~= nil then
                context.raise(`resolveOnLoad of the plug-in "{plugin.name}": {failure.traceback}`)
                return false
            elseif accepted ~= true or session.state ~= "Held" then
                return false
            end
        end
    end
    return true
end

return resolvePlugins
