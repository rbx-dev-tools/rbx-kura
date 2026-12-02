-- The changelog at a release: the `(unreleased)` heading becomes `<version> (<date>)`, with a new
-- empty unreleased section of the same minor version above it. Nil when no heading is unreleased,
-- or the version already has one. Pure.
local parseVersion = require("./parseVersion")

local function releaseChangelog(text: string, version: string, date: string): string?
    local major, minor = parseVersion(version)
    if major == nil or minor == nil or string.find(text, `\n## {version} (`, 1, true) ~= nil then
        return nil
    end
    local first, last = string.find(text, "\n## [^\r\n]-%(unreleased%)")
    if first == nil or last == nil then
        return nil
    end
    return string.sub(text, 1, first - 1)
        .. `\n## {major}.{minor}.x (unreleased)\n\n## {version} ({date})`
        .. string.sub(text, last + 1)
end

return releaseChangelog
