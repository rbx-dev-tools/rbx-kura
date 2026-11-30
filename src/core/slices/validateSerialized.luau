-- Whether a value is a stored form this library can have written (requirement I6, design 22): what
-- a slice may be between `JSONDecode` and its codec, and between its codec and `JSONEncode`. Only
-- nil, booleans, finite numbers, strings that are valid UTF-8, buffers, arrays with no holes and
-- maps whose keys are strings of valid UTF-8, nested at most `SliceFormat.MAX_DEPTH` tables deep.
-- A table that contains itself is nested without end, so the depth refuses it too.
--
-- It runs on what a load read, before any codec, because `JSONDecode` keeps bytes that are not
-- UTF-8 (requirements, section 0): such a string would make the next save raise. Pure, and it never
-- changes what it is given. Returns nil, or what is wrong and where, as a path from the root of the
-- value (`items[3].name: a string that is not valid UTF-8`).
local SliceFormat = require("./SliceFormat")
local asTable = require("../../libraries/asTable")

local check: (value: unknown, path: string, depth: number) -> string?

local function at(path: string, problem: string): string
    return if path == "" then problem else `{path}: {problem}`
end

local function checkTable(fields: { [unknown]: unknown }, path: string, depth: number): string?
    if depth > SliceFormat.MAX_DEPTH then
        return at(path, `a table nested deeper than {SliceFormat.MAX_DEPTH} levels`)
    end
    local length = #fields
    local count, names = 0, 0
    for key, item in fields do
        count += 1
        local inner: string
        if type(key) == "string" then
            names += 1
            if utf8.len(key) == nil then
                return at(path, "a key that is not valid UTF-8")
            end
            inner = if path == "" then key else `{path}.{key}`
        elseif type(key) == "number" then
            if key % 1 ~= 0 or key < 1 or key > length then
                return at(path, "an array with holes")
            end
            inner = `{path}[{key}]`
        else
            return at(path, `a table indexed by a {type(key)}`)
        end
        local problem = check(item, inner, depth + 1)
        if problem ~= nil then
            return problem
        end
    end
    if names > 0 and names ~= count then
        return at(path, "a table that mixes positions and string keys")
    elseif names == 0 and count ~= length then
        return at(path, "an array with holes")
    end
    return nil
end

function check(value: unknown, path: string, depth: number): string?
    local fields = asTable(value)
    if fields ~= nil then
        return checkTable(fields, path, depth)
    elseif type(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            return at(path, "a number that is not finite")
        end
        return nil
    elseif type(value) == "string" then
        return if utf8.len(value) == nil then at(path, "a string that is not valid UTF-8") else nil
    elseif value == nil or type(value) == "boolean" or type(value) == "buffer" then
        return nil
    end
    return at(path, `a {type(value)}`)
end

local function validateSerialized(stored: unknown): string?
    return check(stored, "", 1)
end

return validateSerialized
