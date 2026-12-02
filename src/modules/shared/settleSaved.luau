-- What the module does after a write of a player's record (the `afterSave` of the plug-in, design
-- 34.5, steps 2 and 5). Only a `Saved` write tells anything. The intents of its snapshot are in
-- the key now: those still waiting in memory join the queues, and the `ack` of the writer moves
-- to what the snapshot holds. After a release, the intents of the snapshot not sent yet leave
-- too, with no session: their answer is for the record's next load.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedTypes = require("./SharedTypes")
local ackOf = require("./ackOf")
local queueIntents = require("./queueIntents")
local readZone = require("./readZone")

local function settleSaved(
    state: SharedTypes.State,
    session: PlayerDataTypes.Session,
    outcome: PlayerDataTypes.SaveOutcome,
    save: PlayerDataTypes.SaveContext
)
    if outcome ~= "Saved" then
        return
    end
    local snapshot = readZone(save.memory[state.zone])
    if snapshot == nil then
        return
    end
    state.acks[snapshot.writer] = math.max(state.acks[snapshot.writer] or 0, ackOf(snapshot))
    local host = state.host
    if not host.isHeld(session) then
        queueIntents(state, session, snapshot, false, false)
        return
    end
    local memory = readZone(host.zone(session, state.zone))
    if memory == nil then
        return
    end
    local durable: { [string]: SharedTypes.Intent } = {}
    for seq, intent in snapshot.intents do
        if memory.intents[seq] ~= nil then
            durable[seq] = intent
        end
    end
    queueIntents(state, session, { writer = snapshot.writer, next = snapshot.next, intents = durable }, false, true)
end

return settleSaved
