-- Whether a session is the one this server serves its record with: held, and no release asked
-- for. The coordinator asks nothing new of a session that is not. Once a release landed, every
-- later save of that session answers `Saved` without writing, so an ask made after it would be
-- believed written when it never was.
local PlayerDataTypes = require("../../PlayerDataTypes")
local TransactionTypes = require("./TransactionTypes")

local function isServing(state: TransactionTypes.State, session: PlayerDataTypes.Session): boolean
    return state.host.sessionOf(session.record) == session
end

return isServing
