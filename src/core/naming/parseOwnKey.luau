-- The slot or member record of the player `userId` that a key of the player's own store names
-- (N7): "s<slot>" or "w<world>". Nil for a key `buildName` could not have written there.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function textAfter(part: string, prefix: string): string?
    if string.sub(part, 1, #prefix) ~= prefix then
        return nil
    end
    local text = string.sub(part, #prefix + 1)
    return if string.match(text, NamingFormat.PART_PATTERN) ~= nil then text else nil
end

local function parseOwnKey(key: string, userId: number): NamingTypes.Subject?
    local slot = textAfter(key, NamingFormat.SLOT_PREFIX)
    if slot ~= nil then
        return { kind = "slot", userId = userId, slot = slot }
    end
    local world = textAfter(key, NamingFormat.WORLD_PREFIX)
    if world ~= nil then
        return { kind = "member", userId = userId, world = world }
    end
    return nil
end

return parseOwnKey
