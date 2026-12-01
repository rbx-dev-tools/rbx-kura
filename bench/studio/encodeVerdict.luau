-- A verdict as one line of JSON, with the engine's own encoder (HttpService:JSONEncode on Roblox).
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StudioTypes = require("./StudioTypes")

local function encodeVerdict(services: ServiceTypes.Services, verdict: StudioTypes.Verdict): string
    local json = services.json
    if json == nil then
        error("the Studio harness needs the json port of the services", 0)
    end
    return json.encode(verdict)
end

return encodeVerdict
