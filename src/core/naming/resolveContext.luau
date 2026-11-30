-- The naming context of this server, decided once at start (N3): the environment the game
-- states, or "studio" in Studio and "production" anywhere else. Raises when a configuration asks
-- for production from Studio.
local NamingTypes = require("./NamingTypes")

local function resolveContext(config: NamingTypes.ContextConfig, isStudio: boolean): NamingTypes.Context
    local environment: NamingTypes.Environment = config.environment or (if isStudio then "studio" else "production")
    if isStudio and environment == "production" then
        error("Studio never touches the production stores: give another environment, or none", 0)
    end
    return {
        game = config.game,
        environment = environment,
        dataVersion = config.dataVersion,
        place = config.place,
        testRun = config.testRun,
    }
end

return resolveContext
