-- Lets every plug-in resolve a load (design 11.1): after write 1 and before `loaded`, each is
-- given the session and the zones the record held, in the order the plug-ins registered. A
-- plug-in may yield here; the session holds its record meanwhile and renews its lease. Returns
-- false when one of them refuses the load, or throws: the caller then gives the record back, and
-- the game is told of a `LoadFailed` problem that names the plug-in (X8). The plug-in reports the
-- cause itself when it has one to tell (a trade this build cannot read).
local SessionTypes = require("./SessionTypes")
local reportProblem = require("../report/reportProblem")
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
            local refused = `the load is refused (Unresolved): the plug-in "{plugin.name}" could not resolve the record`
            if failure ~= nil then
                context.raise(`resolveOnLoad of the plug-in "{plugin.name}": {failure.traceback}`)
                reportProblem(context, "LoadFailed", session.id, `{refused}: it raised`, nil, nil)
                return false
            elseif session.state ~= "Held" then
                -- The session ended while the plug-in resolved it: no refusal of the plug-in.
                return false
            elseif accepted ~= true then
                reportProblem(context, "LoadFailed", session.id, refused, nil, nil)
                return false
            end
        end
    end
    return true
end

return resolvePlugins
