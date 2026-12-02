-- The `version` of a `pesde.toml` or a `pesde.lock`: its first line of that name. Pure.
local function readVersion(text: string): string?
    return (string.match("\n" .. text, '\nversion = "([^"\n]*)"'))
end

return readVersion
