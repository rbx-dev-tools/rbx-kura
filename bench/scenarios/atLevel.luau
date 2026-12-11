-- The value a knob of the swarm takes at one level (`SwarmFormat`).
local SwarmTypes = require("./SwarmTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function atLevel(values: SwarmTypes.ByLevel, level: SwarmTypes.SwarmLevel): number
    if level == "off" then
        return values.off
    elseif level == "low" then
        return values.low
    elseif level == "mid" then
        return values.mid
    elseif level == "high" then
        return values.high
    end
    return exhaustiveMatch(level)
end

return atLevel
