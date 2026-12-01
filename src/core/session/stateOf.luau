-- The state of a session as it is now. A wait may have changed it, which one solver does not see:
-- it keeps the state a check made before the wait had narrowed it to.
local SessionTypes = require("./SessionTypes")

local function stateOf(session: SessionTypes.Session): SessionTypes.State
    return session.state
end

return stateOf
