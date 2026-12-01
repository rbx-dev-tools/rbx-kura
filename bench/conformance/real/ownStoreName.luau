-- The name of one of the stores a case uses as a game uses a store per player (requirement N7):
-- the store of the purpose "own" of the run, followed by its index. `parseStoreName` reads it back.
local RealFormat = require("./RealFormat")

local function ownStoreName(runId: string, index: number): string
    if index % 1 ~= 0 or index < 1 or index > RealFormat.MAX_OWN_STORES then
        error(`a store per player has an index from 1 to {RealFormat.MAX_OWN_STORES}, got {index}`, 2)
    end
    if string.match(runId, "^[%w%-]+$") == nil then
        error(`a run id holds letters, digits and dashes only, got "{runId}"`, 2)
    end
    local name = `{RealFormat.STORE_PREFIX}_{runId}_{RealFormat.PURPOSE_OWN}{string.format("%d", index)}`
    if #name > RealFormat.STORE_NAME_LENGTH then
        error(`the store name of run "{runId}" is longer than {RealFormat.STORE_NAME_LENGTH} characters`, 2)
    end
    return name
end

return ownStoreName
