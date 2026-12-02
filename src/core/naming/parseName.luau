-- The inverse of `buildName`: the context, the store kind and the subject a name was built from,
-- or nil for a name `buildName` could not have made. The only place a key or a store name becomes
-- a user id (N1). A negative user id, `u-<n>`, is read in any case: only Studio writes one.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local parseOwnKey = require("./parseOwnKey")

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

local function parseName(name: NamingTypes.Name): (NamingTypes.Context?, string?, NamingTypes.Subject?)
    local parts = string.split(name.store, NamingFormat.SEPARATOR)
    local storeName = parts[1]
    if #parts > 4 or string.match(storeName, NamingFormat.PART_PATTERN) == nil then
        return nil, nil, nil
    end
    -- The store name alone is the main kind, players; any other kind follows it.
    local storeKind = parts[2] or NamingFormat.PLAYER_KIND
    if
        string.match(storeKind, NamingFormat.PART_PATTERN) == nil
        or (parts[2] ~= nil and storeKind == NamingFormat.PLAYER_KIND)
    then
        return nil, nil, nil
    end
    local tester: string? = nil
    local owner: number? = nil
    local index = 3
    if storeKind == NamingFormat.OWN_KIND then
        local part = parts[index]
        if part ~= nil and #parts == 4 then
            tester = textAfter(part, NamingFormat.TESTER_PREFIX)
            if tester == nil then
                return nil, nil, nil
            end
            index += 1
        end
        owner = if parts[index] ~= nil then userOf(parts[index]) else nil
        if owner == nil then
            return nil, nil, nil
        end
        index += 1
    end
    if parts[index] ~= nil then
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
    local context: NamingTypes.Context = { storeName = storeName, tester = tester }
    return context, storeKind, subject
end

return parseName
