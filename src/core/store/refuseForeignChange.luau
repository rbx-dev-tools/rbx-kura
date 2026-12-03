-- Raises when the running thread is the run of a `host.within` of another instance (`withinRuns`):
-- the change about to be kept here would be saved apart from what that run's `settle` adds, the
-- purchase id of a grant among them. Called before memory changes (`keepSlice`, `host.setZone`),
-- so a refused change leaves nothing behind; the run catches the error and reports it with its
-- stack, and a grant refused so changed nothing and is answered NotProcessedYet.
local SessionTypes = require("../session/SessionTypes")
local withinRuns = require("./withinRuns")

local function refuseForeignChange(context: SessionTypes.Context)
    local owner = withinRuns[coroutine.running()]
    if owner == nil or owner == context then
        return
    end
    error(
        `the instance "{context.naming.storeName}" refuses a change made in a grant of another instance, `
            .. `"{owner.naming.storeName}" (host.within): the grant's own save would carry its purchase id `
            .. `without this change, and a crash between the two saves would lose it or grant it twice. `
            .. `A grant changes the records of the instance its receipts module was made on`,
        2
    )
end

return refuseForeignChange
