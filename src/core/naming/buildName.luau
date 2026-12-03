-- The one function that builds a store name and a key (N1, N3). No other code concatenates a
-- name or turns a user id into a key; `parseName` is its inverse. The store name the game gives
-- (`storeName`) is used as is, and every other store of the instance derives from it here:
--
--   player  the store <storeName>; the key u<userId>; u-<n> for a Studio test player
--   world   <storeName>.world; the key w<id>
--   quarantine  <storeName>.quarantine; the key of the record it copies (I4)
--   any other kind  <storeName>.<kind>: a module's store (decisions, shared-<kind>)
--
-- A game may name the world and quarantine stores itself (`storeNames`, `storeOf`): the chosen
-- name then takes the place of `<storeName>.<kind>`. It raises on a part that holds a separator,
-- and on a name over the 50 characters a data store accepts. A negative user id, the test players of a local Studio playtest, is accepted only when
-- `isStudio` is true.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local judgedUserId = require("./judgedUserId")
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

-- `u<userId>`. The negative ids of Studio's test players pass in Studio only (`judgedUserId`).
local function userPart(userId: number, isStudio: boolean?): string
    checkCount("user id", judgedUserId(userId, isStudio))
    return NamingFormat.PLAYER_PREFIX .. string.format("%d", userId)
end

local function buildName(
    context: NamingTypes.Context,
    storeKind: string,
    subject: NamingTypes.Subject?,
    isStudio: boolean?
): NamingTypes.Name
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
    if subject ~= nil and subject.kind == "player" then
        key = userPart(subject.userId, isStudio)
    elseif subject ~= nil and subject.kind == "world" then
        checkPart("world id", subject.id)
        key = NamingFormat.WORLD_PREFIX .. subject.id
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
