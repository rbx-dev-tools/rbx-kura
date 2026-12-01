-- Notes that the thread running now kept a change in the memory of a session, when that thread
-- is the run of a `host.within`: a slice (`keepSlice`) or a zone (`host.setZone`) alike. A grant
-- whose whole effect is a zone, such as the outbox entry of a gift sent with an empty debit,
-- changed memory as much as one that raised a total (design 11.2).
local SessionTypes = require("../session/SessionTypes")

local function markMoved(context: SessionTypes.Context)
    local thread = coroutine.running()
    if context.moved[thread] ~= nil then
        context.moved[thread] = true
    end
end

return markMoved
