-- How an error names a migration step (S5, design 30.6): the slice, the version of the step, and
-- its label when it has one. `slice "inventory" step 2 ("coinsRenamed")`.
local function stepName(key: string, version: number, label: string?): string
    local named = if label ~= nil then ` ("{label}")` else ""
    return `slice "{key}" step {version}{named}`
end

return stepName
