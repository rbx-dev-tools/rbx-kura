-- Whether a data store accepts a value and gives it back unchanged (requirement E7). Refused: a
-- number that is not finite, a function or any other non-data value, a string that is not valid
-- UTF-8, a table that mixes positions and string keys, an array with holes, a key that is neither,
-- and a table that contains itself. A buffer is accepted (a data store keeps its bytes, see
-- measureBytes), unless `options.refuseBuffers` is set. Returns false with the reason.
--
-- `options.known` holds tables frozen whole (`deepFrozen`) and already checked (design 19.4,
-- `checkSlice`): none can have changed since, so the walk skips it. `options.maxDepth` refuses a value nested
-- deeper than that many tables. With `options.located` the reason starts with the path of what is
-- wrong, from the root of the value (`items[3].name: a string that is not valid UTF-8`); the path
-- is built only on the way back from a refusal, so a value that passes pays nothing for it.
local LibraryTypes = require("./LibraryTypes")
local asTable = require("./asTable")
local isFiniteNumber = require("./isFiniteNumber")

type Walk = {
    open: { [unknown]: boolean },
    refuseBuffers: boolean,
    known: { [unknown]: number }?,
    maxDepth: number?,
    -- The keys from what is wrong up to the root, deepest first; nil when no path is asked for.
    trail: { unknown }?,
}

local check: (value: unknown, walk: Walk, depth: number) -> string?

local function checkTable(fields: { [unknown]: unknown }, walk: Walk, depth: number): string?
    local maxDepth = walk.maxDepth
    if maxDepth ~= nil and depth > maxDepth then
        return `a table nested deeper than {maxDepth} levels`
    end
    local known = walk.known
    if known ~= nil and known[fields] ~= nil then
        return nil
    end
    local open = walk.open
    if open[fields] then
        return "a table that contains itself"
    end
    open[fields] = true
    local length = #fields
    local count, names = 0, 0
    for key, item in fields do
        count += 1
        if type(key) == "string" then
            names += 1
            if utf8.len(key) == nil then
                return "a key that is not valid UTF-8"
            end
        elseif type(key) ~= "number" then
            return `a table indexed by a {type(key)}`
        elseif key % 1 ~= 0 or key < 1 or key > length then
            return "an array with holes"
        end
        local problem = check(item, walk, depth + 1)
        if problem ~= nil then
            local trail = walk.trail
            if trail ~= nil then
                table.insert(trail, key)
            end
            return problem
        end
    end
    if names > 0 and names ~= count then
        return "a table that mixes positions and string keys"
    end
    if names == 0 and count ~= length then
        return "an array with holes"
    end
    open[fields] = nil
    return nil
end

function check(value: unknown, walk: Walk, depth: number): string?
    local fields = asTable(value)
    if fields ~= nil then
        return checkTable(fields, walk, depth)
    elseif type(value) == "number" then
        return if isFiniteNumber(value) then nil else "a number that is not finite"
    elseif type(value) == "string" then
        return if utf8.len(value) == nil then "a string that is not valid UTF-8" else nil
    elseif type(value) == "boolean" then
        return nil
    elseif type(value) == "buffer" then
        return if walk.refuseBuffers then "a buffer, which this value refuses" else nil
    end
    return `a {type(value)}`
end

local function isStorable(value: unknown, options: LibraryTypes.StorableOptions?): (boolean, string?)
    if value == nil then
        return false, "nil"
    end
    local trail: { unknown }? = if options ~= nil and options.located then {} else nil
    local problem = check(value, {
        open = {},
        refuseBuffers = options ~= nil and options.refuseBuffers == true,
        known = if options ~= nil then options.known else nil,
        maxDepth = if options ~= nil then options.maxDepth else nil,
        trail = trail,
    }, 1)
    if problem ~= nil and trail ~= nil and #trail > 0 then
        local path = ""
        for index = #trail, 1, -1 do
            local key = trail[index]
            if type(key) == "number" then
                path ..= `[{key}]`
            else
                path ..= if path == "" then tostring(key) else `.{tostring(key)}`
            end
        end
        problem = `{path}: {problem}`
    end
    return problem == nil, problem
end

return isStorable
