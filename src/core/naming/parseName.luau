-- The inverse of `buildName`: the context, the store kind and the subject a name was built from,
-- or nil for a name `buildName` could not have made. The only place a key or a store name becomes
-- a user id (N1).
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local parseOwnKey = require("./parseOwnKey")

local function environmentOf(text: string): NamingTypes.Environment?
    if text == NamingFormat.ENVIRONMENT_NAMES.production then
        return "production"
    elseif text == NamingFormat.ENVIRONMENT_NAMES.staging then
        return "staging"
    elseif text == NamingFormat.ENVIRONMENT_NAMES.test then
        return "test"
    elseif text == NamingFormat.ENVIRONMENT_NAMES.studio then
        return "studio"
    end
    return nil
end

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
local function userOf(part: string, environment: NamingTypes.Environment): number?
    local userId = countAfter(part, NamingFormat.PLAYER_PREFIX)
    if userId == nil and environment == "studio" then
        local count = countAfter(part, NamingFormat.PLAYER_PREFIX .. "-")
        userId = if count ~= nil and count > 0 then -count else nil
    end
    return userId
end

local function parseKey(key: string, environment: NamingTypes.Environment): (boolean, NamingTypes.Subject?, string?)
    if key == "" then
        return true, nil, nil
    end
    local parts = string.split(key, NamingFormat.SEPARATOR)
    local userId = userOf(parts[1], environment)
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
    if #parts < 4 or #parts > 8 then
        return nil, nil, nil
    end
    local game, storeKind = parts[1], parts[2]
    local environment: NamingTypes.Environment? = environmentOf(parts[3])
    local dataVersion = countAfter(parts[4], NamingFormat.VERSION_PREFIX)
    if
        string.match(game, NamingFormat.PART_PATTERN) == nil
        or string.match(storeKind, NamingFormat.PART_PATTERN) == nil
        or environment == nil
        or dataVersion == nil
    then
        return nil, nil, nil
    end
    -- Each optional part starts with its own letter, in the order `buildName` writes them.
    local place: number? = nil
    local testRun: string? = nil
    local tester: string? = nil
    local owner: number? = nil
    local index = 5
    local function starts(prefix: string): boolean
        local part = parts[index]
        return part ~= nil and string.sub(part, 1, #prefix) == prefix
    end
    if starts(NamingFormat.PLACE_PREFIX) then
        place = countAfter(parts[index], NamingFormat.PLACE_PREFIX)
        if place == nil then
            return nil, nil, nil
        end
        index += 1
    end
    if starts(NamingFormat.RUN_PREFIX) then
        testRun = textAfter(parts[index], NamingFormat.RUN_PREFIX)
        if testRun == nil then
            return nil, nil, nil
        end
        index += 1
    end
    if storeKind == NamingFormat.OWN_KIND then
        if starts(NamingFormat.TESTER_PREFIX) then
            tester = textAfter(parts[index], NamingFormat.TESTER_PREFIX)
            if tester == nil then
                return nil, nil, nil
            end
            index += 1
        end
        owner = if parts[index] ~= nil then userOf(parts[index], environment) else nil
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
        local ok, read, keyTester = parseKey(name.key, environment)
        if not ok then
            return nil, nil, nil
        end
        subject, tester = read, keyTester
    end
    local context: NamingTypes.Context = {
        game = game,
        environment = environment,
        dataVersion = dataVersion,
        place = place,
        tester = tester,
        testRun = testRun,
    }
    return context, storeKind, subject
end

return parseName
