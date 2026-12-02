-- The text of a `pesde.toml` or a `pesde.lock` at another version: its first `version` line, and in
-- a lock file the graph entries of the packages of the workspace (`kura/<name>@<version>`). The
-- dependencies of the workspace name no version. Pure.
local function setVersion(text: string, old: string, new: string): string
    local escaped = string.gsub(old, "%.", "%%.")
    local lined = string.gsub("\n" .. text, '\nversion = "[^"\n]*"', `\nversion = "{new}"`, 1)
    local graphed = string.gsub(lined, `(kura/%w+@){escaped}([ "])`, `%1{new}%2`)
    return string.sub(graphed, 2)
end

return setVersion
