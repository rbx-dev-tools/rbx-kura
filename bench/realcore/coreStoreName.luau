-- The store name of one run of the core suite (requirement N3): the suite's prefix and the run id,
-- `rbxpd-ci-gh-<workflow run>-<attempt>`. The core uses it as is and derives the other stores of
-- the run from it, so the cleanup finds every store a run wrote to by this name alone.
local CoreRunFormat = require("./CoreRunFormat")

local function coreStoreName(runId: string): string
    return CoreRunFormat.GAME .. "-" .. runId
end

return coreStoreName
