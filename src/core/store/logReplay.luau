-- Adds a write to the replay log of a session (requirement A11, design 20.2), when its slice has
-- the replay check on. The arguments of an operation are frozen as they are logged: they are what
-- the replay will run again, and a change made to them after the call is a defect the replay
-- finds (a buffer cannot be frozen, so a buffer written in place shows there). Past
-- `ControlFormat.REPLAY_MAX_ENTRIES` the log stops growing and the replay of the next save is
-- skipped; it starts again from the next confirmed save.
local ControlFormat = require("../control/ControlFormat")
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")

local function logReplay(context: SessionTypes.Context, session: SessionTypes.Session, entry: SessionTypes.ReplayEntry)
    local replay = session.replay
    if replay == nil or replay.overflowed or not context.slices.slices[entry.slice].replayCheck then
        return
    end
    if #replay.entries >= ControlFormat.REPLAY_MAX_ENTRIES then
        replay.overflowed = true
        return
    end
    if entry.kind == "operation" then
        deepFreeze(entry.args)
    end
    table.insert(replay.entries, entry)
end

return logReplay
