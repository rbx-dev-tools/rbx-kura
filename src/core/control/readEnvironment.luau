-- Where this server runs, for the development checks (requirement C4): Studio, the test world (the
-- memory world of `testing/` and the bench, which mark their servers), or a live server.
local ControlTypes = require("./ControlTypes")
local ServiceTypes = require("../services/ServiceTypes")

local function readEnvironment(server: ServiceTypes.Server): ControlTypes.Environment
    if server.isStudio then
        return "studio"
    elseif server.testWorld == true then
        return "test"
    end
    return "live"
end

return readEnvironment
