-- The one function that builds a store name and a key (N1, N3). No other code concatenates a
-- name or turns a user id into a key; `parseName` is its inverse. The store name the game gives
-- (`storeName`) is used as is, and every other store of the instance derives from it here:
--
--   player  the store <storeName>; the key u<userId>, then .t<tester> when set; u-<n> for a
--           Studio test player
--   world   <storeName>.world; the key w<id>
--   own     the store of one player's slots and member records (N7): <storeName>.own, then
--           .t<tester> when set and .u<userId> last; the key s<slot> or w<world>
--   quarantine  <storeName>.quarantine; the key of the record it copies (I4), and for a slot or a
--           member record u<userId>, then .t<tester> when set, then .s<slot> or .w<world>
--   any other kind  <storeName>.<kind>: a module's store (decisions, switches, shared-<kind>)
--   manifest  kura.manifest, key "manifest", whatever the store name (N5)
--
-- A game may name the world, quarantine and own stores itself (`storeNames`, `storeOf`): the
-- chosen name then takes the place of `<storeName>.<kind>`. It raises on a part that holds a separator, and on a name over the 50 characters a data store
-- accepts. A negative user id, the test players of a local Studio playtest, is accepted only when
-- `isStudio` is true.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local storeOf = require("./storeOf")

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
-- section 0): accepted in Studio only, where no real player ever is.
local function userPart(userId: number, isStudio: boolean?): string
    if isStudio and userId < 0 then
        checkCount("user id", -userId)
    else
        checkCount("user id", userId)
    end
    return NamingFormat.PLAYER_PREFIX .. string.format("%d", userId)
end

local function testerSuffix(context: NamingTypes.Context): string
    local tester = context.tester
    if tester == nil then
        return ""
    end
    checkPart("tester", tester)
    return NamingFormat.SEPARATOR .. NamingFormat.TESTER_PREFIX .. tester
end

local function buildName(
    context: NamingTypes.Context,
    storeKind: string,
    subject: NamingTypes.Subject?,
    isStudio: boolean?
): NamingTypes.Name
    if storeKind == NamingFormat.MANIFEST_KIND then
        -- One fixed store, whatever the store name (N5): it lists the names of every environment,
        -- and holds no player data.
        return { store = NamingFormat.MANIFEST_STORE, key = NamingFormat.MANIFEST_KEY }
    end
    local separator = NamingFormat.SEPARATOR
    checkPart("store name", context.storeName)
    checkPart("store kind", storeKind)
    local store = storeOf(context, storeKind)
    if store ~= context.storeName then
        -- A chosen name holds no separator; `<storeName>.<kind>` is two checked parts.
        for _, part in string.split(store, separator) do
            checkPart("store name", part)
        end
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
        store ..= testerSuffix(context) .. separator .. userPart(userId, isStudio)
    elseif subject ~= nil and subject.kind == "player" then
        key = userPart(subject.userId, isStudio) .. testerSuffix(context)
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
        key = userPart(userId, isStudio) .. testerSuffix(context) .. separator .. last
    elseif subject ~= nil then
        error(`a {subject.kind} record lives in the store of its player's own records`, 0)
    end
    if #store > NamingFormat.MAX_STORE_LENGTH then
        error(
            `the store name "{store}" is over {NamingFormat.MAX_STORE_LENGTH} characters: shorten storeName,`
                .. ` or choose a shorter name for the store "{storeKind}"`,
            0
        )
    end
    if #key > NamingFormat.MAX_KEY_LENGTH then
        error(`the key "{key}" is over {NamingFormat.MAX_KEY_LENGTH} characters`, 0)
    end
    return { store = store, key = key }
end

return buildName
