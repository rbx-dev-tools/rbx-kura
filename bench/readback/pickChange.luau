-- A random change of a slice's current value for the read-back property: every part of the value
-- is a candidate, with the changes that fit its kind. A number is set or grows, a string or a
-- boolean is set, a table of named fields gains a key or loses one (an item bought, an item sold,
-- a field dropped), an array gains or loses its last element. Keys are visited in a sorted order,
-- so a seed picks the same change at every run.
local ReadBackTypes = require("./ReadBackTypes")
local SimTypes = require("../sim/SimTypes")
local asTable = require("../../src/libraries/asTable")

local function sortedKeys(holder: { [unknown]: unknown }): { string | number }
    local keys: { string | number } = {}
    for key in holder do
        if type(key) == "string" or type(key) == "number" then
            table.insert(keys, key)
        end
    end
    table.sort(keys, function(a: string | number, b: string | number): boolean
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function extended(path: { string | number }, key: string | number): { string | number }
    local longer = table.clone(path)
    table.insert(longer, key)
    return longer
end

local function randomValue(prng: SimTypes.Prng): unknown
    local kind = prng.integer(1, 4)
    if kind == 1 then
        return prng.integer(0, 50)
    elseif kind == 2 then
        return true
    elseif kind == 3 then
        return `v{prng.integer(0, 9)}`
    end
    return { count = prng.integer(1, 5) }
end

local function pickChange(prng: SimTypes.Prng, value: unknown): ReadBackTypes.Change
    local candidates: { ReadBackTypes.Change } = {}
    local function offer(change: ReadBackTypes.Change)
        table.insert(candidates, change)
    end
    local function walk(part: unknown, path: { string | number })
        local holder = asTable(part)
        if holder == nil then
            local kind = type(part)
            if kind == "number" then
                offer({ kind = "set", path = path, value = prng.integer(0, 99) })
                offer({ kind = "add", path = path, value = prng.integer(-3, 5) })
            elseif kind == "string" then
                offer({ kind = "set", path = path, value = `s{prng.integer(10, 99)}` })
            elseif kind == "boolean" then
                offer({ kind = "set", path = path, value = not part })
            end
            return
        end
        if holder[1] ~= nil then
            offer({ kind = "append", path = path, value = prng.integer(0, 9) })
            offer({ kind = "pop", path = path })
        else
            local key = `k{prng.integer(1, 6)}`
            offer({ kind = "insert", path = path, key = key, value = randomValue(prng) })
            if next(holder) == nil and #path > 0 then
                -- An empty table may be an array; the root of a slice is a table of fields.
                offer({ kind = "append", path = path, value = prng.integer(0, 9) })
            end
        end
        for _, key in sortedKeys(holder) do
            local inner = extended(path, key)
            if type(key) == "string" then
                -- Selling an item, dropping a field: the change a deep fill undid at the next load.
                offer({ kind = "remove", path = inner })
                offer({ kind = "remove", path = inner })
            end
            walk(holder[key], inner)
        end
    end
    walk(value, {})
    return candidates[prng.integer(1, #candidates)]
end

return pickChange
