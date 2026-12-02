-- The probe of the Studio storage fallback (requirement A18, design 29.2): one read of `probe`, a
-- key of the main store no record has (`StorageFormat.PROBE_KEY`), through the port of Roblox's data stores. Yields once.
--
-- An error that says Studio has no access (`noAccessCause`) answers "memory" with its cause. A
-- read that answers, a throttle code, an outage, any other error and a read with no answer in
-- time answer "roblox": an outage in Studio is still an outage, never a reason to serve memory.
local NamingTypes = require("../naming/NamingTypes")
local ServiceTypes = require("./ServiceTypes")
local StorageFormat = require("./StorageFormat")
local callWithin = require("../../libraries/callWithin")
local noAccessCause = require("./noAccessCause")

local function chooseStorage(
    services: ServiceTypes.Services,
    probe: NamingTypes.Name
): (ServiceTypes.StorageChoice, string?)
    local tasks = services.tasks
    local answer = callWithin(
        tasks.spawn,
        tasks.delay,
        tasks.resume,
        StorageFormat.PROBE_TIMEOUT_SECONDS,
        function(): boolean
            services.dataStores.getFresh(probe.store, probe.key)
            return true
        end
    )
    if answer.status == "raised" then
        local cause = noAccessCause(answer.failure.message)
        if cause ~= nil then
            return "memory", cause
        end
    end
    return "roblox", nil
end

return chooseStorage
