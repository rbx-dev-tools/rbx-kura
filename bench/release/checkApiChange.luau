-- Whether a release may ship the public API it has (CONTRIBUTING.md, "The public API"): the
-- snapshot of the code must be the file, and a name the snapshot of the last release had and this
-- one lacks (a removal or a rename) needs a new major version. `previous` is nil when the last
-- release has no snapshot. Returns the problem, or nil. Pure.
local findRemoved = require("../api/findRemoved")
local parseVersion = require("./parseVersion")

local function checkApiChange(previous: string?, written: string, built: string, from: string, to: string): string?
    if written ~= built then
        return "the public API differs from bench/api/kura.api.txt: run lune run api -- --write and review the diff"
    elseif previous == nil then
        return nil
    end
    local removed = findRemoved(previous, built)
    local fromMajor = parseVersion(from)
    local toMajor = parseVersion(to)
    if #removed == 0 or (fromMajor ~= nil and toMajor ~= nil and toMajor > fromMajor) then
        return nil
    end
    return `{#removed} public names of {from} are gone, which only a major version may do:\n  {table.concat(
        removed,
        "\n  "
    )}`
end

return checkApiChange
