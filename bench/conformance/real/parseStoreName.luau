-- The run and the purpose a store name was built from by `storeName` or `ownStoreName`, or nil for
-- any other name. The purpose of a store per player is "own", whatever its index.
local RealFormat = require("./RealFormat")

local function parseStoreName(name: string): (string?, string?)
    local prefix, runId, purpose, index = string.match(name, "^([^_]+)_([%w%-]+)_(%l+)(%d*)$")
    if prefix ~= RealFormat.STORE_PREFIX or runId == nil or purpose == nil then
        return nil, nil
    end
    local named = index == "" and table.find(RealFormat.PURPOSES, purpose) ~= nil
    local digits: string = index or ""
    local own = purpose == RealFormat.PURPOSE_OWN and digits ~= "" and string.sub(digits, 1, 1) ~= "0"
    if not named and not own then
        return nil, nil
    end
    return runId, purpose
end

return parseStoreName
