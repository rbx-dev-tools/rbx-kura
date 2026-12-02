-- Tells the health of the data stores (requirement A32, design 32.3) what became of one data store
-- call of the core: a load, a save, a fresh read, a view. A transform that refused to write is
-- an answer: the service answered.
local HealthTypes = require("./HealthTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("../session/SessionTypes")
local classifyThrottle = require("../budget/classifyThrottle")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function tellCall<R>(context: SessionTypes.Context, answer: LibraryTypes.CallAnswer<R>)
    local health = context.health
    if health == nil then
        return
    end
    local call: HealthTypes.Call
    if answer.status == "returned" then
        call = "answered"
    elseif answer.status == "raised" then
        call = if classifyThrottle(answer.failure.message) ~= nil then "throttled" else "failed"
    elseif answer.status == "timeout" then
        call = "timeout"
    else
        exhaustiveMatch(answer.status)
        return
    end
    health.called(call)
end

return tellCall
