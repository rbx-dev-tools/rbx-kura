-- Reads what the service holds for a key now, not what this server cached (design 6.5), and waits
-- for the answer at most `seconds`. Nil when the read failed or gave no answer: a failed read is
-- never taken for an absent key.
local NamingTypes = require("../naming/NamingTypes")
local SessionTypes = require("./SessionTypes")
local callWithin = require("../../libraries/callWithin")
local tellCall = require("../health/tellCall")

local function readFresh(context: SessionTypes.Context, name: NamingTypes.Name, seconds: number): SessionTypes.Read?
    local services = context.services
    local function read(): SessionTypes.Read
        local value, info = services.dataStores.getFresh(name.store, name.key)
        return { value = value, info = info }
    end
    local answer = callWithin(services.tasks.spawn, services.tasks.delay, services.tasks.resume, seconds, read)
    tellCall(context, answer)
    if answer.status == "returned" then
        return answer.value
    end
    return nil
end

return readFresh
