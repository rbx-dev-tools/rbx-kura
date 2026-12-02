-- Puts the intents of a player's record that are not queued yet in the queues of their keys
-- (design 34.5, steps 2 and 4): those a saved snapshot carried (`retry` false: never sent), or
-- those a load found (`retry` true: the server that held the record may have sent them). An
-- intent whose operation this build does not declare stays in the record, unsent: its `giveBack`
-- would be unknown here.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedTypes = require("./SharedTypes")
local queueOperation = require("./queueOperation")
local sortedKeys = require("../../libraries/sortedKeys")

local function queueIntents(
    state: SharedTypes.State,
    session: PlayerDataTypes.Session,
    zone: SharedTypes.Zone,
    retry: boolean,
    held: boolean
)
    local queued = state.queued[session.sessionId] or {}
    state.queued[session.sessionId] = queued
    for _, seq in sortedKeys(zone.intents) do
        local intent = zone.intents[seq]
        local number = tonumber(seq)
        if not queued[seq] and number ~= nil and state.declared[intent.operation] ~= nil then
            queued[seq] = true
            queueOperation(state, intent.key, {
                sent = {
                    writer = zone.writer,
                    seq = number,
                    operation = intent.operation,
                    args = intent.args,
                    seen = intent.seen,
                    retry = retry,
                    ack = 0,
                },
                -- A record released already gets its answer at its next load.
                session = if held then session else nil,
                control = nil,
            })
        end
    end
end

return queueIntents
