-- The context of one player when the configuration isolates them (N4): another profile under the
-- same user id. Without an override it is the server's context.
local NamingTypes = require("./NamingTypes")

local function applyOverride(context: NamingTypes.Context, override: NamingTypes.Override?): NamingTypes.Context
    if override == nil then
        return context
    end
    return {
        storeName = context.storeName,
        names = context.names,
        tester = override.tester,
        -- The context of one player: it isolates nobody else.
        testers = nil,
    }
end

return applyOverride
