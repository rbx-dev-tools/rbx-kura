-- The name of a data store of one test run (requirement N3: the name is decided in one place, from
-- the context). Here the context is the run and what the store is for; `parseStoreName` is the
-- inverse. The library's own naming function, with its environments, comes with the library.
local RealFormat = require("./RealFormat")

local function storeName(runId: string, purpose: string): string
    if string.match(runId, "^[%w%-]+$") == nil then
        error(`a run id holds letters, digits and dashes only, got "{runId}"`, 2)
    end
    if table.find(RealFormat.PURPOSES, purpose) == nil then
        error(`no store purpose named "{purpose}"`, 2)
    end
    local name = `{RealFormat.STORE_PREFIX}_{runId}_{purpose}`
    if #name > RealFormat.STORE_NAME_LENGTH then
        error(`the store name of run "{runId}" is longer than {RealFormat.STORE_NAME_LENGTH} characters`, 2)
    end
    return name
end

return storeName
