-- Whether a session is the one its instance serves its record with: held, and no release asked
-- for. The coordinator asks nothing new of a session that is not. Once a release landed, every
-- later save of that session answers `Saved` without writing, so an ask made after it would be
-- believed written when it never was. `host` is the host of the instance that holds the record.
local Kura = require("./roblox_packages/Kura")

local function isServing(host: Kura.Host, session: Kura.Session): boolean
    return host.sessionOf(session.record) == session
end

return isServing
