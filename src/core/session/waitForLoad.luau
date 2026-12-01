-- Yields until this server holds the record of an id, and answers its session, or says why not
-- (requirement A23): a load refused, with the load's reason; `Left`, its load was given up by its
-- caller because the player left (`bindPlayers` gives it up when the visit ends); `Timeout`,
-- `maxSeconds` passed; `Closing`, the server shuts down. It never polls: it is woken by the load
-- itself (`loadSession`, `answerLoadRefused`) or by its own time limit.
--
-- A load replaced by a newer one of the same record answers nothing here: that newer load will.
-- With no time limit, a caller waits until a load of that id answers, so a caller for a player
-- who is not on this server gives a limit.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local answerLoadWaits = require("./answerLoadWaits")

type Answer = PlayerDataTypes.Result<PlayerDataTypes.Session>

local function waitForLoad(context: SessionTypes.Context, id: PlayerDataTypes.Id, maxSeconds: number?): Answer
    if maxSeconds ~= nil and (type(maxSeconds) ~= "number" or maxSeconds ~= maxSeconds or maxSeconds < 0) then
        error(`waitForLoad: maxSeconds must be a number that is not negative, got {tostring(maxSeconds)}`, 2)
    end
    local held = context.held[id]
    if held ~= nil then
        return { ok = true, value = held.handle }
    elseif context.closing then
        return { ok = false, reason = "Closing" }
    elseif maxSeconds == 0 then
        return { ok = false, reason = "Timeout" }
    end

    local wait: SessionTypes.LoadWait = { thread = coroutine.running(), answer = nil, cancelTimer = nil }
    local waits = context.loadWaits[id]
    if waits == nil then
        waits = {}
        context.loadWaits[id] = waits
    end
    table.insert(waits, wait)
    if maxSeconds ~= nil then
        wait.cancelTimer = context.services.tasks.delay(maxSeconds, function()
            -- The timer's own thread runs this: its cancel must not be called from it.
            wait.cancelTimer = nil
            answerLoadWaits(context, id, { ok = false, reason = "Timeout" }, wait)
        end)
    end
    while true do
        local answer = wait.answer
        if answer ~= nil then
            return answer
        end
        coroutine.yield()
    end
end

return waitForLoad
