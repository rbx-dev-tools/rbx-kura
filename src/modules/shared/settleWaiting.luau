-- What the key answered for one operation this server sent (design 34.4, 34.5). The player path
-- applies the answer to the player's record (`answerIntent`), or leaves it to the record's next
-- load when it was sent for a release. The server path settles the game's `Pending`
-- (`resultOfAnswer`) and moves its `ack` over what it settled.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedTypes = require("./SharedTypes")
local answerIntent = require("./answerIntent")
local resultOfAnswer = require("./resultOfAnswer")

local function settleWaiting(state: SharedTypes.State, waiting: SharedTypes.Waiting, answer: SharedTypes.Answer)
    local writer = waiting.sent.writer
    if writer ~= state.writer then
        local session = waiting.session
        if session ~= nil then
            answerIntent(state, session, waiting, answer)
        end
        return
    end
    -- The server path keeps its answers in memory only: its `ack` follows what it settled.
    state.settled[waiting.sent.seq] = true
    local ack = state.acks[writer] or 0
    while state.settled[ack + 1] do
        state.settled[ack + 1] = nil
        ack += 1
    end
    state.acks[writer] = ack
    if answer.kind == "unknown" then
        state.host.services.report.count("SharedUnresolved", 1)
    end
    local control = waiting.control
    if control ~= nil then
        local status: PlayerDataTypes.PendingStatus, result: PlayerDataTypes.Result<nil> = resultOfAnswer(answer)
        control.settle(status, result)
    end
end

return settleWaiting
