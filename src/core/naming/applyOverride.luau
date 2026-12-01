-- The context of one player when the configuration isolates them (N4): another profile under the
-- same user id, a fresh data version, or both. Without an override it is the server's context.
local NamingTypes = require("./NamingTypes")

local function applyOverride(context: NamingTypes.Context, override: NamingTypes.Override?): NamingTypes.Context
    if override == nil then
        return context
    end
    return {
        game = context.game,
        environment = context.environment,
        dataVersion = override.dataVersion or context.dataVersion,
        place = context.place,
        tester = override.tester or context.tester,
        testRun = context.testRun,
        -- The context of one player: it isolates nobody else.
        testers = nil,
    }
end

return applyOverride
