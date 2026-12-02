-- The first Roblox value inside a value: a datatype such as a Vector3, a CFrame or an EnumItem, or
-- an Instance, none of which a data store keeps. Returns the name `typeof` gives it and its path from
-- the root (`spawn.position`, "" for the value itself), or nil when the value holds none. Only the
-- refusal of an edit calls it, so the walk costs nothing to a value that passes.
local asTable = require("./asTable")
local formatPath = require("./formatPath")

local function engineName(value: unknown): string?
    local kind = type(value)
    if kind == "vector" then
        -- Luau's native vector, which is what a Vector3 is on Roblox.
        return "Vector3"
    elseif kind == "userdata" then
        return typeof(value)
    end
    return nil
end

local function walk(value: unknown, seen: { [unknown]: boolean }, trail: { unknown }): string?
    local name = engineName(value)
    if name ~= nil then
        return name
    end
    local fields = asTable(value)
    if fields == nil or seen[fields] then
        return nil
    end
    seen[fields] = true
    for key, item in fields do
        local found = walk(item, seen, trail)
        if found ~= nil then
            table.insert(trail, key)
            return found
        end
    end
    return nil
end

local function findEngineValue(value: unknown): (string?, string)
    local trail: { unknown } = {}
    local name = walk(value, {}, trail)
    return name, if name ~= nil then formatPath(trail) else ""
end

return findEngineValue
