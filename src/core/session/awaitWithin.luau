-- Holds a save back while a `host.within` runs on this server (design 11.2, requirement T5). A
-- grant runs with no yield, but what it calls may start a save at once in a thread of its own
-- (`inbox.send` asks one, a game's listener may call `saveAsync`): that save must not take its
-- snapshot before the purchase id joins the memory, or one write could carry the gift without the
-- id. The save waits here, before its snapshot, and `runWithin` wakes it once the grant and its
-- purchase id are both in memory. Never waits when no `within` runs.
local SessionTypes = require("./SessionTypes")

local function awaitWithin(context: SessionTypes.Context)
    while context.withins > 0 do
        table.insert(context.withinWaiters, coroutine.running())
        coroutine.yield()
    end
end

return awaitWithin
