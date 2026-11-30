-- An empty set of results, to be filled by addRecord.
local ImmutTypes = require("../ImmutTypes")

local function createResults(): ImmutTypes.Results
    return { metas = {}, probes = {}, shapes = {}, times = {}, checks = {}, ends = {}, unreadable = 0 }
end

return createResults
