-- What the zone `passes` becomes in a write: the union of the stored zone and of memory, so a
-- write never forgets a grant the key holds. Nil while no pass was granted. Pure.
local readPasses = require("./readPasses")

local function mergePasses(stored: unknown, memory: unknown): { [string]: boolean }?
    local granted = readPasses(stored)
    for passId in readPasses(memory) do
        granted[passId] = true
    end
    return if next(granted) ~= nil then granted else nil
end

return mergePasses
