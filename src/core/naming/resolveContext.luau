-- The naming context of this server, decided once at start (N3): the environment the game
-- states, or "studio" in Studio and "production" anywhere else, and the players the configuration
-- isolates (N4). Raises when a configuration asks for production from Studio, and on a tester
-- override that is not one.
local NamingTypes = require("./NamingTypes")
local asTable = require("../../libraries/asTable")

local function readTesters(value: unknown): { [number]: NamingTypes.Override }?
    if value == nil then
        return nil
    end
    local entries = asTable(value)
    if entries == nil then
        error("testers must map user ids to overrides", 0)
    end
    local testers: { [number]: NamingTypes.Override } = {}
    for userId, entry in entries do
        local fields = asTable(entry)
        local tester = if fields then fields.tester else nil
        local dataVersion = if fields then fields.dataVersion else nil
        local valid = type(userId) == "number"
            and userId % 1 == 0
            and fields ~= nil
            and (tester == nil or type(tester) == "string")
            and (dataVersion == nil or (type(dataVersion) == "number" and dataVersion % 1 == 0 and dataVersion >= 0))
            and (tester ~= nil or dataVersion ~= nil)
        if not valid or type(userId) ~= "number" then
            error(`testers: the entry {tostring(userId)} needs a user id and a tester name or a data version`, 0)
        end
        testers[userId] = {
            tester = if type(tester) == "string" then tester else nil,
            dataVersion = if type(dataVersion) == "number" then dataVersion else nil,
        }
    end
    return testers
end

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
        testers = readTesters(config.testers),
    }
end

return resolveContext
