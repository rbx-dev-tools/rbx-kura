-- What a save's outcome does to the replay log (design 20.2). A confirmed write drops the entries
-- it covered and makes the slices it sent the new base: the log starts again from what the store
-- holds. A log that passed its bound starts again from memory, since nothing was logged past it.
-- Any other outcome keeps the log whole: the next save replays from the older base.
local SessionTypes = require("./SessionTypes")

local function settleReplay(session: SessionTypes.Session, confirmed: boolean)
    local replay = session.replay
    if replay == nil then
        return
    end
    local cut = replay.cut
    replay.cut = nil
    if not confirmed or cut == nil then
        return
    end
    if replay.overflowed then
        replay.base = table.clone(session.data)
        replay.entries = {}
        replay.overflowed = false
        return
    end
    replay.base = cut.data
    replay.entries = table.move(replay.entries, cut.count + 1, #replay.entries, 1, {})
end

return settleReplay
