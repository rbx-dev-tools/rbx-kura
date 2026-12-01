-- Where two values first differ, compared deeply (design 20.1, 20.2): nil when they are equal, or
-- the path of the first difference, such as `items[3].count`, or `(root)`. Tables are equal when
-- they have the same keys and equal values under each; NaN equals NaN, so a value is always equal
-- to itself; anything else is compared with `==`. Keys are visited in a sorted order, so the path
-- named is the same at every run. A pair of tables already being compared counts as equal, so a
-- value that contains itself ends the walk. After the path come the two values found there, for a
-- message that shows them (`spawn[2]: 5 then 5.5`).
local asTable = require("./asTable")

local function keyOrder(a: unknown, b: unknown): boolean
    local kindA, kindB = type(a), type(b)
    if kindA ~= kindB then
        return kindA < kindB
    elseif kindA == "number" then
        -- The casts state what the checks proved: two numbers, then two strings.
        return (a :: number) < (b :: number)
    elseif kindA == "string" then
        return (a :: string) < (b :: string)
    end
    return tostring(a) < tostring(b)
end

local function pathTo(path: string, key: unknown): string
    if type(key) == "string" and string.find(key, "^[%a_][%w_]*$") ~= nil then
        return if path == "" then key else `{path}.{key}`
    end
    return `{path}[{tostring(key)}]`
end

local function walk(
    a: unknown,
    b: unknown,
    path: string,
    open: { [unknown]: { [unknown]: boolean } }
): (string?, unknown, unknown)
    if rawequal(a, b) or (a ~= a and b ~= b) then
        return nil, nil, nil
    end
    local left, right = asTable(a), asTable(b)
    if left == nil or right == nil then
        -- `==` for what is not a table: two equal datatypes (Vector3 values) are two objects.
        if left == nil and right == nil and a == b then
            return nil, nil, nil
        end
        return (if path == "" then "(root)" else path), a, b
    end
    local pairsOpen = open[left]
    if pairsOpen ~= nil and pairsOpen[right] then
        return nil, nil, nil
    end
    if pairsOpen == nil then
        pairsOpen = {}
        open[left] = pairsOpen
    end
    pairsOpen[right] = true
    local keys: { unknown } = {}
    for key in left do
        table.insert(keys, key)
    end
    for key in right do
        if left[key] == nil then
            table.insert(keys, key)
        end
    end
    table.sort(keys, keyOrder)
    for _, key in keys do
        local found, here, there = walk(left[key], right[key], pathTo(path, key), open)
        if found ~= nil then
            return found, here, there
        end
    end
    pairsOpen[right] = nil
    return nil, nil, nil
end

local function findDifference(a: unknown, b: unknown): (string?, unknown, unknown)
    return walk(a, b, "", {})
end

return findDifference
