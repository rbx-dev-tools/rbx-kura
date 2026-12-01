-- The one function that builds a store name and a key (N1, N3). No other code concatenates a
-- name or turns a user id into a key; `parseName` is its inverse.
--
--   store   <game>.<kind>.<env>.v<dataVersion>, then .p<place> and .r<testRun> when set
--   player  u<userId>, then .t<tester> when set; u-<n> for a Studio test player
--   world   w<id>
--   manifest  <game>.manifest, key "manifest" (N5)
--
-- It raises on a part that holds a separator, on a name over the 50 characters a data store
-- accepts, and when `isStudio` is true for a production context: Studio never touches production,
-- whatever the configuration says.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function checkPart(what: string, part: string)
    if string.match(part, NamingFormat.PART_PATTERN) == nil then
        error(`the {what} "{part}" may only hold letters, digits, underscores and dashes`, 0)
    end
end

local function checkCount(what: string, count: number)
    if count % 1 ~= 0 or count < 0 then
        error(`the {what} must be a whole number that is not negative, got {count}`, 0)
    end
end

local function buildName(
    context: NamingTypes.Context,
    storeKind: string,
    subject: NamingTypes.Subject?,
    isStudio: boolean?
): NamingTypes.Name
    if isStudio and context.environment == "production" then
        error("Studio never touches the production stores", 0)
    end
    local separator = NamingFormat.SEPARATOR
    checkPart("game", context.game)
    if storeKind == NamingFormat.MANIFEST_KIND then
        -- One fixed store per game, whatever the environment and the version (N5): it lists the
        -- names of every environment, and holds no player data.
        return { store = context.game .. separator .. storeKind, key = NamingFormat.MANIFEST_KEY }
    end
    checkPart("store kind", storeKind)
    checkCount("data version", context.dataVersion)
    local parts: { string } = {
        context.game,
        storeKind,
        NamingFormat.ENVIRONMENT_NAMES[context.environment],
        NamingFormat.VERSION_PREFIX .. string.format("%d", context.dataVersion),
    }
    if context.place ~= nil then
        checkCount("place", context.place)
        table.insert(parts, NamingFormat.PLACE_PREFIX .. string.format("%d", context.place))
    end
    if context.testRun ~= nil then
        checkPart("test run", context.testRun)
        table.insert(parts, NamingFormat.RUN_PREFIX .. context.testRun)
    end
    local store = table.concat(parts, separator)
    if #store > NamingFormat.MAX_STORE_LENGTH then
        error(`the store name "{store}" is over {NamingFormat.MAX_STORE_LENGTH} characters`, 0)
    end

    local key = ""
    if subject ~= nil and subject.kind == "player" then
        -- A local playtest of Studio gives its players the user ids -1, -2... (requirements,
        -- section 0): accepted in the studio environment only, where no real player ever is.
        if context.environment == "studio" and subject.userId < 0 then
            checkCount("user id", -subject.userId)
        else
            checkCount("user id", subject.userId)
        end
        key = NamingFormat.PLAYER_PREFIX .. string.format("%d", subject.userId)
        if context.tester ~= nil then
            checkPart("tester", context.tester)
            key ..= separator .. NamingFormat.TESTER_PREFIX .. context.tester
        end
    elseif subject ~= nil and subject.kind == "world" then
        checkPart("world id", subject.id)
        key = NamingFormat.WORLD_PREFIX .. subject.id
    end
    if #key > NamingFormat.MAX_KEY_LENGTH then
        error(`the key "{key}" is over {NamingFormat.MAX_KEY_LENGTH} characters`, 0)
    end
    return { store = store, key = key }
end

return buildName
