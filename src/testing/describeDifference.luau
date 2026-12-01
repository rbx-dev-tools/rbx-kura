-- Where a value differs from the one a snapshot file holds, for a message of the snapshot test
-- (design 30.8): `at spawn[2]: 5 then 5.5`, the file's value first; nil when they are equal.
local findDifference = require("../libraries/findDifference")

local function shown(value: unknown): string
    if type(value) == "string" then
        return string.format("%q", value)
    elseif type(value) == "table" then
        return "a table"
    elseif value == nil then
        return "nothing"
    end
    return tostring(value)
end

local function describeDifference(kept: unknown, given: unknown): string?
    local path, here, there = findDifference(kept, given)
    if path == nil then
        return nil
    end
    return `at {path}: {shown(here)} then {shown(there)}`
end

return describeDifference
