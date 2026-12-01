-- Answers the callers of `waitForLoad` waiting on one id (requirement A23), or one of them: the
-- session once loaded, the reason a load was refused for, `Left`, or `Timeout`. Each caller is
-- answered once, its time limit cancelled, and its thread woken through `tasks.resume` (E12).
-- Never yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")

local function answerLoadWaits(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id,
    answer: PlayerDataTypes.Result<PlayerDataTypes.Session>,
    only: SessionTypes.LoadWait?
)
    local waits = context.loadWaits[id]
    if waits == nil then
        return
    end
    local answered: { SessionTypes.LoadWait } = {}
    for index = #waits, 1, -1 do
        local wait = waits[index]
        if only == nil or wait == only then
            table.remove(waits, index)
            table.insert(answered, 1, wait)
        end
    end
    if #waits == 0 then
        context.loadWaits[id] = nil
    end
    for _, wait in answered do
        wait.answer = answer
        local cancelTimer = wait.cancelTimer
        wait.cancelTimer = nil
        if cancelTimer ~= nil then
            cancelTimer()
        end
        context.services.tasks.resume(wait.thread, true)
    end
end

return answerLoadWaits
