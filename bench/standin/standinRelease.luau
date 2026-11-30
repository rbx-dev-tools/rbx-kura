-- Saves and releases a session of the stand-in, in one write, tried again until it lands or the
-- give-up delay passed. Yields. From the first call the session is no longer "held" for value.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")
local standinEnd = require("./standinEnd")
local standinSave = require("./standinSave")

-- A call, so that neither solver keeps what it knew of the state from before a save.
local function hasEnded(memory: StandinTypes.Memory): boolean
    return memory.state == "Ended"
end

local function standinRelease(context: StandinTypes.Context, memory: StandinTypes.Memory): InboxTypes.SaveOutcome
    local clocks = context.services.clocks
    local started = clocks.clock()
    local outcome: InboxTypes.SaveOutcome = "NotOwned"
    while not hasEnded(memory) do
        outcome = standinSave(context, memory, true)
        if hasEnded(memory) then
            break
        elseif clocks.clock() - started >= StandinFormat.RELEASE_GIVE_UP_SECONDS then
            standinEnd(context, memory)
            break
        end
        context.services.tasks.wait(1)
    end
    return outcome
end

return standinRelease
