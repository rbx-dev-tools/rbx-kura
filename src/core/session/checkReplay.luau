-- The replay check at a save (requirement A11, design 20.2), when the snapshot is taken: replays
-- the log of the session and reports the first difference, then marks what this save covers. A
-- log past its bound is not replayed, with a warning. The check reports and never stops the save:
-- the defect it finds is in the game's code, and the data in memory is what the game sees.
local SessionTypes = require("./SessionTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")
local replayLog = require("./replayLog")

local function checkReplay(context: SessionTypes.Context, session: SessionTypes.Session)
    local replay = session.replay
    if replay == nil then
        return
    end
    if replay.overflowed then
        context.services.report.warn(
            `the replay check of {session.name.key} is skipped for this save: over {#replay.entries} writes since the last one`
        )
    else
        local failure, difference = callGame(context.detectYields, replayLog, context, replay, session.data)
        if failure ~= nil then
            context.raise(`the replay check of {session.name.key} {failureVerb(failure.kind)}: {failure.traceback}`)
        elseif difference ~= nil then
            context.raise(`{difference}, in {session.name.key}`)
        end
    end
    replay.cut = { count = #replay.entries, data = table.clone(session.data) }
end

return checkReplay
