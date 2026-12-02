-- The inverse of `buildName`: the context, the store kind and the subject a name was built from,
-- or nil for a name `buildName` could not have made. The only place a key or a store name becomes
-- a user id (N1). A negative user id, `u-<n>`, is read in any case: only Studio writes one. Given
-- the context of an instance, the kind of a store is read from the names it chose (`storeNames`);
-- without one, from the default names `<storeName>.<kind>`.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local parseOwnKey = require("./parseOwnKey")
local storeOf = require("./storeOf")

-- The number written after `prefix`, when the part is that prefix and digits with no padding.
local function countAfter(part: string, prefix: string): number?
    if string.sub(part, 1, #prefix) ~= prefix then
        return nil
    end
    local digits = string.sub(part, #prefix + 1)
    local count = tonumber(digits)
    if count == nil or string.match(digits, "^%d+$") == nil or string.format("%d", count) ~= digits then
        return nil
    end
    return count
end

local function textAfter(part: string, prefix: string): string?
    if string.sub(part, 1, #prefix) ~= prefix then
        return nil
    end
    local text = string.sub(part, #prefix + 1)
    return if string.match(text, NamingFormat.PART_PATTERN) ~= nil then text else nil
end

-- The user id of `u<userId>`, and of `u-<n>` for a Studio test player (buildName).
local function userOf(part: string): number?
    local userId = countAfter(part, NamingFormat.PLAYER_PREFIX)
    if userId == nil then
        local count = countAfter(part, NamingFormat.PLAYER_PREFIX .. "-")
        userId = if count ~= nil and count > 0 then -count else nil
    end
    return userId
end

local function parseKey(key: string): (boolean, NamingTypes.Subject?, string?)
    if key == "" then
        return true, nil, nil
    end
    local parts = string.split(key, NamingFormat.SEPARATOR)
    local userId = userOf(parts[1])
    if userId ~= nil and #parts <= 2 then
        local tester: string? = nil
        if #parts == 2 then
            tester = textAfter(parts[2], NamingFormat.TESTER_PREFIX)
            if tester == nil then
                return false, nil, nil
            end
        end
        return true, { kind = "player", userId = userId }, tester
    end
    local worldId = textAfter(parts[1], NamingFormat.WORLD_PREFIX)
    if worldId ~= nil and #parts == 1 then
        return true, { kind = "world", id = worldId }, nil
    end
    return false, nil, nil
end

-- The store name, the store kind, and the parts written after the store of that kind (the tester
-- and the user id of a player's own store), or nil for a store this naming could not have made.
-- Without a context the store name is the first part and the kind the second, as `buildName`
-- names them by default; with one, the kind is read from the names of the context (`storeOf`).
local function splitStore(store: string, context: NamingTypes.Context?): (string?, string?, { string })
    local separator = NamingFormat.SEPARATOR
    if context == nil then
        local parts = string.split(store, separator)
        if #parts > 4 then
            return nil, nil, {}
        end
        -- The store name alone is the main kind, players; any other kind follows it.
        local storeKind = parts[2] or NamingFormat.PLAYER_KIND
        if parts[2] ~= nil and storeKind == NamingFormat.PLAYER_KIND then
            return nil, nil, {}
        end
        return parts[1], storeKind, { table.unpack(parts, 3) }
    end
    local storeName = context.storeName
    if store == storeName then
        return storeName, NamingFormat.PLAYER_KIND, {}
    end
    for _, kind in NamingFormat.CHOSEN_KINDS do
        local base = storeOf(context, kind)
        if kind ~= NamingFormat.OWN_KIND and store == base then
            return storeName, kind, {}
        elseif kind == NamingFormat.OWN_KIND and string.sub(store, 1, #base + 1) == base .. separator then
            return storeName, kind, string.split(string.sub(store, #base + 2), separator)
        end
    end
    -- Any other kind is a module's store, `<storeName>.<kind>`; a kind the game named itself is
    -- never also found under its default name.
    local prefix = storeName .. separator
    if string.sub(store, 1, #prefix) ~= prefix then
        return nil, nil, {}
    end
    local parts = string.split(string.sub(store, #prefix + 1), separator)
    local storeKind = parts[1]
    if #parts ~= 1 or storeKind == NamingFormat.PLAYER_KIND or table.find(NamingFormat.CHOSEN_KINDS, storeKind) then
        return nil, nil, {}
    end
    return storeName, storeKind, {}
end

local function parseName(
    name: NamingTypes.Name,
    context: NamingTypes.Context?
): (NamingTypes.Context?, string?, NamingTypes.Subject?)
    local storeName, storeKind, rest = splitStore(name.store, context)
    if
        storeName == nil
        or storeKind == nil
        or string.match(storeName, NamingFormat.PART_PATTERN) == nil
        or string.match(storeKind, NamingFormat.PART_PATTERN) == nil
    then
        return nil, nil, nil
    end
    local tester: string? = nil
    local owner: number? = nil
    local index = 1
    if storeKind == NamingFormat.OWN_KIND then
        local part = rest[index]
        if part ~= nil and #rest == 2 then
            tester = textAfter(part, NamingFormat.TESTER_PREFIX)
            if tester == nil then
                return nil, nil, nil
            end
            index += 1
        end
        owner = if rest[index] ~= nil then userOf(rest[index]) else nil
        if owner == nil then
            return nil, nil, nil
        end
        index += 1
    end
    if rest[index] ~= nil then
        return nil, nil, nil
    end
    local subject: NamingTypes.Subject? = nil
    if owner ~= nil then
        subject = parseOwnKey(name.key, owner)
        if subject == nil then
            return nil, nil, nil
        end
    else
        local ok, read, keyTester = parseKey(name.key)
        if not ok then
            return nil, nil, nil
        end
        subject, tester = read, keyTester
    end
    local names = if context ~= nil then context.names else nil
    local parsed: NamingTypes.Context = { storeName = storeName, names = names, tester = tester }
    return parsed, storeKind, subject
end

return parseName
