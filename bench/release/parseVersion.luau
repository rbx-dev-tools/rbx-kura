-- The three numbers of a version written `major.minor.patch`, nil for any other text. Pure.
local function parseVersion(text: string): (number?, number?, number?)
    local major, minor, patch = string.match(text, "^(%d+)%.(%d+)%.(%d+)$")
    return tonumber(major), tonumber(minor), tonumber(patch)
end

return parseVersion
