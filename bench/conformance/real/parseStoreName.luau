-- The run and the purpose a store name was built from by `storeName`, or nil for any other name.
local RealFormat = require("./RealFormat")

local function parseStoreName(name: string): (string?, string?)
    local prefix, runId, purpose = string.match(name, "^([^_]+)_([%w%-]+)_(%l+)$")
    if prefix ~= RealFormat.STORE_PREFIX or runId == nil or purpose == nil then
        return nil, nil
    end
    if table.find(RealFormat.PURPOSES, purpose) == nil then
        return nil, nil
    end
    return runId, purpose
end

return parseStoreName
