-- Whether `version` is a `major.minor.patch` that comes after `current`. Pure.
local parseVersion = require("./parseVersion")

local function isNewer(version: string, current: string): boolean
    local major, minor, patch = parseVersion(version)
    local oldMajor, oldMinor, oldPatch = parseVersion(current)
    if major == nil or minor == nil or patch == nil then
        return false
    elseif oldMajor == nil or oldMinor == nil or oldPatch == nil then
        return false
    elseif major ~= oldMajor then
        return major > oldMajor
    elseif minor ~= oldMinor then
        return minor > oldMinor
    end
    return patch > oldPatch
end

return isNewer
