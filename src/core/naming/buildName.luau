-- The one function that builds a store name and a key (N1, N3). No other code concatenates a
-- name or turns a user id into a key; `parseName` is its inverse.
--
--   store   <game>.<kind>.<env>.v<dataVersion>, then .p<place> and .r<testRun> when set
--   player  u<userId>, then .t<tester> when set; u-<n> for a Studio test player
--   world   w<id>
--   own     the store of one player's slots and member records (N7): the store above, then
--           .t<tester> when set and .u<userId> last; the key s<slot> or w<world>
--   manifest  <game>.manifest, key "manifest" (N5)
--   quarantine  the store above; the key of the record it copies (I4), and for a slot or a
--           member record u<userId>, then .t<tester> when set, then .s<slot> or .w<world>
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

-- `u<userId>`. A local playtest of Studio gives its players the user ids -1, -2... (requirements,
-- section 0): accepted in the studio environment only, where no real player ever is.
local function userPart(context: NamingTypes.Context, userId: number): string
    if context.environment == "studio" and userId < 0 then
        checkCount("user id", -userId)
    else
        checkCount("user id", userId)
    end
    return NamingFormat.PLAYER_PREFIX .. string.format("%d", userId)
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

    local key = ""
    if storeKind == NamingFormat.OWN_KIND then
        -- The tester and the user id close the store name, the user id last: a data store
        -- template then names every store of one player (N6, N7).
        local userId: number
        if subject ~= nil and subject.kind == "slot" then
            checkPart("slot", subject.slot)
            userId = subject.userId
            key = NamingFormat.SLOT_PREFIX .. subject.slot
        elseif subject ~= nil and subject.kind == "member" then
            checkPart("world id", subject.world)
            userId = subject.userId
            key = NamingFormat.WORLD_PREFIX .. subject.world
        else
            error("the store of a player's own records names a slot or a member record", 0)
        end
        if context.tester ~= nil then
            checkPart("tester", context.tester)
            table.insert(parts, NamingFormat.TESTER_PREFIX .. context.tester)
        end
        table.insert(parts, userPart(context, userId))
    elseif subject ~= nil and subject.kind == "player" then
        key = userPart(context, subject.userId)
        if context.tester ~= nil then
            checkPart("tester", context.tester)
            key ..= separator .. NamingFormat.TESTER_PREFIX .. context.tester
        end
    elseif subject ~= nil and subject.kind == "world" then
        checkPart("world id", subject.id)
        key = NamingFormat.WORLD_PREFIX .. subject.id
    elseif subject ~= nil and storeKind == NamingFormat.QUARANTINE_KIND then
        -- The copy of a slot or a member record (I4): one quarantine store for every player, so
        -- the user id moves from the store name into the key.
        local userId, last = 0, ""
        if subject.kind == "slot" then
            checkPart("slot", subject.slot)
            userId, last = subject.userId, NamingFormat.SLOT_PREFIX .. subject.slot
        elseif subject.kind == "member" then
            checkPart("world id", subject.world)
            userId, last = subject.userId, NamingFormat.WORLD_PREFIX .. subject.world
        end
        key = userPart(context, userId)
        if context.tester ~= nil then
            checkPart("tester", context.tester)
            key ..= separator .. NamingFormat.TESTER_PREFIX .. context.tester
        end
        key ..= separator .. last
    elseif subject ~= nil then
        error(`a {subject.kind} record lives in the store of its player's own records`, 0)
    end
    local store = table.concat(parts, separator)
    if #store > NamingFormat.MAX_STORE_LENGTH then
        error(`the store name "{store}" is over {NamingFormat.MAX_STORE_LENGTH} characters`, 0)
    end
    if #key > NamingFormat.MAX_KEY_LENGTH then
        error(`the key "{key}" is over {NamingFormat.MAX_KEY_LENGTH} characters`, 0)
    end
    return { store = store, key = key }
end

return buildName
