-- The naming context of this server, decided once at start (N3): the store name the game gives,
-- used as is, and the players the configuration isolates (N4). Raises on a store name that is
-- missing, that holds a character a name cannot, or that is too long for the longest store name
-- the core derives from it (`<storeName>.quarantine`), so a game finds out at creation and not at
-- its first quarantine; and on a tester override that is not one.
local NamingFormat = require("./NamingFormat")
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
        local valid = type(userId) == "number"
            and userId % 1 == 0
            and fields ~= nil
            and type(tester) == "string"
            and string.match(tester, NamingFormat.PART_PATTERN) ~= nil
        if fields ~= nil then
            for field in fields do
                valid = valid and field == "tester"
            end
        end
        if not valid or type(userId) ~= "number" or type(tester) ~= "string" then
            error(`testers: the entry {tostring(userId)} needs a user id and a tester name`, 0)
        end
        testers[userId] = { tester = tester }
    end
    return testers
end

local function resolveContext(storeName: unknown, testers: unknown, acknowledgedReset: unknown): NamingTypes.Context
    if acknowledgedReset ~= nil and type(acknowledgedReset) ~= "string" then
        error("acknowledgedReset names the new store name of a reset: a string", 0)
    end
    if type(storeName) ~= "string" then
        error("storeName is required: the name of the data store of this instance, used as is", 0)
    end
    if string.match(storeName, NamingFormat.PART_PATTERN) == nil then
        error(`the store name "{storeName}" may only hold letters, digits, underscores and dashes`, 0)
    end
    local context: NamingTypes.Context = { storeName = storeName, testers = readTesters(testers) }
    local longest = storeName .. NamingFormat.SEPARATOR .. NamingFormat.QUARANTINE_KIND
    if #longest > NamingFormat.MAX_STORE_LENGTH then
        error(
            `the store name "{storeName}" is too long: the longest store name derived from it, "{longest}",`
                .. ` is over {NamingFormat.MAX_STORE_LENGTH} characters`,
            0
        )
    end
    return context
end

return resolveContext
