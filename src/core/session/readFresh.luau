-- Reads what the service holds for a key now, not what this server cached (design 6.5), and waits
-- for the answer at most `seconds`. Nil when the read failed or gave no answer: a failed read is
-- never taken for an absent key. A call that raised also answers its message.
local NamingTypes = require("../naming/NamingTypes")
local SessionTypes = require("./SessionTypes")
local callWithin = require("../../libraries/callWithin")
local tellCall = require("../health/tellCall")

local function readFresh(
    context: SessionTypes.Context,
    name: NamingTypes.Name,
    seconds: number
): (SessionTypes.Read?, string?)
    local services = context.services
    local function read(): SessionTypes.Read
        local value, info = services.dataStores.getFresh(name.store, name.key)
        return { value = value, info = info }
    end
    local answer = callWithin(services.tasks.spawn, services.tasks.delay, services.tasks.resume, seconds, read)
    tellCall(context, answer)
    if answer.status == "returned" then
        return answer.value, nil
    elseif answer.status == "raised" then
        return nil, answer.failure.message
    end
    return nil, nil
end

return readFresh
