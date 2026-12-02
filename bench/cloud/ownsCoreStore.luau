-- Whether a data store belongs to the given run of the core suite: a name the core's naming
-- function built from the store name of that run (`coreStoreName`). Any other name is somebody
-- else's and is never deleted.
local coreStoreName = require("../realcore/coreStoreName")
local parseName = require("../../src/core/naming/parseName")

local function ownsCoreStore(name: string, runId: string): boolean
    local context = parseName({ store = name, key = "" })
    return context ~= nil and context.storeName == coreStoreName(runId)
end

return ownsCoreStore
