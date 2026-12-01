-- Gives a session whose teleport was cancelled back to the game (design 23.1): it is held again,
-- its data can be changed, and its periodic save is armed. Its exits follow the usual rule: they
-- open with the lease of its last confirmed save, so after a failed write they stay closed until
-- the next `Saved`. `from` is the state the caller found the session in: a session that left it
-- meanwhile (released, ended) is left as it is.
local SessionTypes = require("./SessionTypes")
local announceExits = require("./announceExits")
local scheduleSaves = require("./scheduleSaves")

local function reopenSession(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    from: "Teleporting" | "Resolving"
)
    if session.state ~= from then
        return
    end
    session.state = "Held"
    -- The next save takes a new snapshot: the collectors run again, those of a slice a plug-in
    -- reserved at the write of the teleport included.
    session.finalCollected = false
    session.uncollected = {}
    announceExits(context, session)
    scheduleSaves(context, session)
end

return reopenSession
